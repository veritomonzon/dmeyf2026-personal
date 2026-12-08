# Segunda competencia: selección stepwise de experimentos con perillas

## 1. Objetivo
Construir la configuración final para predecir 202108 (entrega: miércoles 09-dic-2026, 23:59)
incorporando de a uno los experimentos con efecto positivo en ganancia, cada uno controlado por una
perilla del archivo de configuración. La decisión se toma por ganancia, no por AUC. Se pensaron dos
modelos: el modelo 1, con componentes estables en walk-forward, y el modelo 2, definido a través
de stepwise con componentes que muestran ganancia en 202106 (sección 4).

## 2. Workflow base: BF_nuevo
- `BF_nuevo.ipynb` (G. Denicolay, repo DMEyF_Exp_Colaborativos), extraído celda por celda en
  `Exp_15B_VM.R` (Exp 15B) y reutilizado en `bf-nuevo/bf-nuevo.R`. Con las perillas en su valor por
  defecto, `bf-nuevo.R` reproduce exactamente a `Exp_15B_VM.R`.
- Preprocesamiento: data quality (variable todo cero en un mes pasa a NA en ese mes) y FE histórico
  (lags y deltas de orden 1 y 2): 762 columnas.
- BO: entrenamiento 201901-202104, partición 70/30 estratificada al azar (fold 1 entrena, fold 2
  valida), undersampling de CONTINUA 0,10, métrica AUC en el fold 2. 12 evaluaciones (diseño inicial de
  mlr3mbo, sin iteraciones inteligentes), `kmaldicion` = 1, `ksemillerio` = 1. Rangos:
  `num_iterations` 64-4096, `num_leaves` 16-2048, `min_sum_hessian_in_leaf` 1e-6 a 0,1.
  Fijos: `learning_rate` 0,005, `feature_fraction` 0,5, `feature_fraction_bynode` 0,2,
  `min_data_in_leaf` 0, `max_bin` 31.
- Entrenamiento final: 201901-202104 completo con undersampling 0,10, 10 semillas, gap 202105,
  predicción y evaluación en 202106.
- Ejecución: `Rscript bf-nuevo.R <yaml> <primigenia>`; `exp_name` = `exp_name` del yaml +
  `_<primigenia>`. Cada carpeta de resultados guarda la copia del yaml con que corrió. Un solo yaml,
  que se modifica por máquina (rutas y `num_threads`).

### 2.1 Por qué BF_nuevo y no wf-rare
- wf-rare (paso 0, 6 primigenias): ganancia máxima en 202106, mediana 486,2 M (rango 481,5-498,4 M).
- BF_nuevo (15B_baseline, 5 primigenias): mediana 491,17 M; ensamble de primigenias 495,82 M.
- BF_nuevo elige modelos grandes (3.661-4.059 árboles, 1.299-1.924 hojas, `learning_rate` 0,005);
  wf-rare usa 32 árboles x 32 hojas.
- La rama wf-rare se da de baja.

## 3. Perillas
Cada perilla es un campo del bloque `training:` de `config-bf.yaml`. Su valor por defecto reproduce
el 15B_baseline.

| Perilla | Valores (defecto en negrita) | Etapa | Evidencia previa | Estado |
|---|---|---|---|---|
| `pesos` | **`ninguno`** \| `exp_invertido` \| `lineal_invertido` | Entrenamiento (BO y final); validación y 202106 sin pesos | `exp_invertido`: Exp 15B, +7,17 M, 10/10, p Holm 0,006. `lineal_invertido`: Exp 15B, 10 primigenias, sin Holm en el diseño original (exploratorio) | descartada: `exp_invertido` no se sostiene en walk-forward (chequeado por otro grupo); `lineal_invertido` cae fuera de 202106 (sección 5.1) |
| `vida_media` | **6** | Solo con `exp_invertido` | Fijada a priori en Exp 15B | — |
| `fe_intrames` | **`false`** \| `true` | Después de data quality y antes de los lags/deltas | Grupo A, v3: 78 FE seleccionadas vs baseline 6/6, p = 0,016, mediana +4,62 M | componente del modelo final (fe78); walk-forward completo el 07-dic, se queda (sección 4.1) |
| `campos_quitar` | **vacío** \| `["internet", "tmobile_app", "cmobile_app_trx"]` (menos3) \| `["internet"]` (sinint) | Después de data quality y antes del FE | Grupo "atributos que restan", Experimento 23: 501.215.000 contra baseline 500.005.000 | menos3 no entra: cae fuera de 202106 (sección 5.1); sinint entra al modelo final (sección 4.2) |
| `bo_ranking` | **1** \| 6 | Entrenamiento final: fila de `BO_log.txt` (ordenado por AUC) que se usa | G. Denicolay, J-Clase 16. Réplica exploratoria sobre el baseline (sección 5.2): fila 6 5/5, mediana +1,21 M | el paso 3 no se corrió; en producción queda en 1 |
| `kmaldicion` | **1** \| 3 (a confirmar) | BO: cuando una evaluación supera a la mejor hasta ese momento, se reentrena con k−1 semillas más de LightGBM y se registra la AUC mínima. Es el campo `bayesian: kmaldicion` del yaml; no requiere cambios al script | Corrección de la maldición del ganador incluida en BF_nuevo; sin evidencia previa propia | no se corrió: en la réplica de `bo_ranking` ganó la fila 6
| `undersampling` | **0,10** | Entrenamiento | Exp undersampling | descartado: no dio en los experimentos colaborativos; queda en 0,10 |
| `peso_baja1` | a definir | Target | Exp target | descartado: no dio en los experimentos colaborativos |
| `ensamble` | a definir | Producción | Exp ensambles | descartado como perilla: no dio en los experimentos colaborativos. El modelo final es un ensamble de componentes elegido con el stepwise (sección 4.2) |

Parámetro de ejecución: `bo_reutilizar` (**vacío**). Toma el `BO_log.txt` de otra
corrida de la misma primigenia, saltea la BO y corre solo el entrenamiento final. El resultado es igual
al de correr la BO porque el entrenamiento final vuelve a fijar la semilla. Se usa en `bo_ranking` y
en el walk-forward. En producción no se usa: cada corrida hace su BO nueva (sección 6).

Pesos por mes: se definen sobre los meses de `train_final` y se normalizan a media 1 sobre las filas de
entrenamiento. `exp_invertido`: peso 1 en el mes más viejo, se divide por 2 cada `vida_media` meses
hacia lo reciente. `lineal_invertido`: peso n en el mes más viejo y 1 en el más reciente.

FE intrames: `fe_intrames_grupoA.R`, copia sin cambios del script de producción del Grupo A (repo
tomasroel/DMeyf_Competencias, `experimentos_colaborativos/v3`). Agrega 78 variables; con sus lags y
deltas quedan ~1.150 columnas.

## 4. Protocolo de decisión
- Métrica primaria: ganancia máxima suavizada del ensamble de 10 semillas en 202106 (media móvil
  centrada de 1001 envíos sobre la ganancia acumulada). Se reporta también la cantidad de envíos.
- Primigenias: 333331, 444443, 555557, 666667, 121313, 777781.
- Paso k: configuración acumulada + X contra configuración acumulada, pareado por primigenia. Una
  perilla por paso.
- Entra X si la mediana de la diferencia es > 0 y p < 0,05 (Wilcoxon pareado exacto, unilateral).
  Con 6 pares equivale a 6/6 positivas (p = 0,016) o 5/6 con la negativa entre las dos de menor
  magnitud (p = 0,031 o 0,047).
- Si un paso compara más de un valor de la misma perilla (paso 1: `exp_invertido` y
  `lineal_invertido`), se corrige por Holm sobre esas comparaciones; con 2, la de menor p necesita
  p < 0,025 (6/6). Si entran ambos, se adopta el de mayor mediana de la diferencia.
- Si X no entra, la configuración acumulada no cambia.
- Recorrido: primero se probó cada perilla por separado en 202106 (`pesos` con `exp_invertido` y
  `lineal_invertido`, `fe_intrames`, `bo_ranking` y menos3). Después de la clase del 03-dic se
  siguieron dos caminos. Modelo 1: los experimentos que mejoraron en 202106 se probaron en
  walk-forward (menos3, fe78 y `lineal_invertido`; `exp_invertido` ya estaba descartado) y quedó
  baseline + fe78. Modelo 2: junto con los TP del fin de semana, se armó un ensamble con stepwise que
  evalúa solo mejoras en 202106 (candidatos fe78, menos3, `lineal_invertido`, EPIC y sinint) y quedó
  baseline + fe78 + sinint, el modelo que se entrega. El detalle de cada modelo está en las
  secciones 4.1 y 5.1 (modelo 1) y 4.2 y 5.2 (modelo 2).

### 4.1 Modelo 1: estabilidad en walk-forward 
- Motivo: para este modelo un candidato entra al modelo final solo si también gana fuera de 202106.
- Ventanas: predecir 202104, 202105 y 202106. Cada ventana corre `train`, `validate`, `train_final`
  y `future` un mes hacia atrás y mantiene un mes de gap (p. ej., `future` 202105: `train_final`
  201901-202103, gap 202104). Yamls `bf-nuevo/wf<mes>_<brazo>.yaml`, `exp_name`
  `comp02bf_wf<mes>_<brazo>`.
- Hiperparámetros: `bo_reutilizar` sobre los `BO_log.txt` del Exp 15B (15B_baseline; 15B_lineal_invertido
  para `lineal_invertido`). 10 semillas finales y las 6 primigenias de screening.
- Candidatos: menos3 (`campos_quitar`), fe78 (`fe_intrames: true`) y `lineal_invertido`, cada uno
  contra el baseline de la misma ventana y primigenia. `exp_invertido` no se corre ya que es lo que probó una compañera y no se mantuvo la estabilidad.
- Con pocos pares fuera de 202106 la decisión es descriptiva (cantidad de diferencias positivas y su
  tamaño), sin Wilcoxon.
- menos3 y fe78 no se combinan: el FE intrames usa `tmobile_app` y `cmobile_app_trx`, que menos3
  quita antes del FE.
- Resultado: los experimentos que mejoraron en 202106 se probaron en walk-forward nos quedamos con baseline + fe78:
  - `lineal_invertido`: descartado, pierde en 3 de 4 pares fuera de 202106.
  - menos3: descartado, pierde en los 5 pares fuera de 202106.
  - fe78: se queda; sumado al baseline gana en 202106 (6/6, mediana +6,76 M), 202105 (4/6, +2,30 M)
    y 202104 (5/6, +1,75 M). 

### 4.2 Modelo 2: stepwise de modelos ensamblados 
- Motivo: para este modelo un candidato entra si, sumado al ensamble, mejora la ganancia en 202106.
  Lo que se entrega es el ensamble, así que se evalúa el aporte de cada componente al ensamble y no
  si le gana solo al baseline.
- Ventana: solo 202106 (train_final 201901-202104, gap 202105), 6 primigenias.
- Hiperparámetros: `bo_reutilizar` sobre los `BO_log.txt` del Exp 15B, 10 semillas finales. EPIC usa
  su propio workflow, con su BO y 128 semillas finales.
- Candidatos: fe78, menos3, `lineal_invertido`, sinint (baseline sin la variable `internet`) y EPIC
  (workflow de G. Denicolay, `wf-epic.ipynb`, rama wf-epic, commit ff7854c, extraído en
  `wf-epic/wf-epic.R`; cambios marcados `[comp02]`, la lógica de modelado no cambia).
- Ensamble: promedio simple de las probabilidades de los componentes, por primigenia.
- Stepwise bidireccional (`analisis/ensamble_walkforward.R`): arranca en el baseline, que queda fijo.
  En cada paso entra el candidato de mayor mediana de la diferencia (con − sin) entre los que tienen
  p < 0,05 (Wilcoxon exacto unilateral, 6 pares), y sale el componente de menor aporte entre los que
  tienen p ≥ 0,10. Para cuando nadie entra ni sale. Sin corrección por comparaciones múltiples: con 6
  pares el p mínimo es 0,016 y Holm sobre 5 candidatos no admitiría ninguno.
- Resultado: nos quedamos con baseline + fe78 + sinint (mediana 499,92 M en 202106; modelo 1:
  498,59 M; baseline: 489,75 M):
  - Paso 1: los 5 candidatos mejoran al baseline (6/6, p = 0,016); entra fe78, el de mayor mediana
    (+6,76 M).
  - Paso 2, sobre baseline + fe78: entra sinint (6/6, mediana +2,25 M, p = 0,016). No entran menos3
    (4/6, +0,62 M, p = 0,16), `lineal_invertido` (5/6, +1,46 M, p = 0,16) ni EPIC (3/6, −0,59 M,
    p = 0,58).
  - Paso 3, sobre baseline + fe78 + sinint: no entra ninguno (menos3 2/6, −0,97 M; `lineal_invertido`
    3/6, +0,15 M; EPIC 2/6, −1,25 M) y no sale ninguno.
  - Descriptivo (no decide): sinint en lugar del baseline, (sinint + fe78) − (base + fe78), gana en
  6/6, mediana +3,3 M (rango +2,70 a +5,09). No cambia el modelo: se elegiría después de ver los
  resultados, no se comparó contra el modelo 2 y saca el baseline, el único componente con
  walk-forward. Queda como experimento futuro (sección 9).

## 5. Registro de pasos
### 5.1 Walk-forward del modelo 1
Diferencia candidato − baseline en ganancia máxima suavizada (M), misma ventana y primigenia:

| Candidato | 202106 | 202105 | 202104 | Positivas fuera de 202106 |
|---|---|---|---|---|
| menos3 | 6/6, mediana +3,89 | 444443 −3,23; 555557 −8,31 | 333331 −2,17; 444443 −3,21; 555557 −0,78 | 0/5 |
| `lineal_invertido` | 6/6, mediana +6,89 | 444443 −5,16; 555557 −7,65 | 333331 +3,97; 444443 −0,79 | 1/4 |
| fe78 (base + fe78 − base) | 6/6, mediana +6,76 | 4/6, mediana +2,30 (−1,73 a +3,85) | 5/6, mediana +1,75 (−2,15 a +6,50) | 9/12 |

- `lineal_invertido` se frenó con 4 pares: pierde en 3, y la única positiva (+3,97) es menor que la
  peor negativa (−7,65).
- Envíos en el máximo de base + fe78: mediana 12.598 en 202106 y 8.592 fuera de 202106 (12 pares,
  rango 7.982-10.119).
- Chequeo de distribución de las 3 variables de menos3 (`analisis/drift_menos3.R`, agregados por
  mes): las 3 cambian de definición en 202010 y quedan estables después (`internet`: de ~6,5 % a
  ~96-97 % de ceros; `tmobile_app`: de ~35 % a ~95-97 %; `cmobile_app_trx`: de media ~40 a ~0,7).
  202106-202108 no muestran un cambio nuevo. El quiebre está dentro del entrenamiento de todas las
  ventanas, así que el walk-forward es una prueba válida, y el 6/6 de menos3 en 202106 parece propio
  de ese mes.

### 5.2 Stepwise del modelo 2
  Experimentos en 202106, 6 primigenias, diferencia pareada contra la configuración indicada:

| Paso | Configuración | Corridas | Comparada contra | n | Mediana Δ (M) | Positivas | p | Decisión | Fecha |
|---|---|---|---|---|---|---|---|---|---|
| 0 | BF_nuevo (`pesos: ninguno`) | `15B_baseline` | — | 6 | — | — | — | base | 03-dic |
| 1a | 0 + `pesos: exp_invertido` | `15B_exp_invertido` | 0 | 6 | +5,39 | 6/6 | 0,016 | descartado: no se sostiene en walk-forward (sección 4.1) | 04-dic |
| 1b | 0 + `pesos: lineal_invertido` | `15B_lineal_invertido` | 0 | 6 | +6,89 | 6/6 | 0,016 | descartado en walk-forward (sección 5.1) | 06-dic |
| 2 | 0 + `fe_intrames: true` (fe78) | `comp02bf_wf202106_fe78` | 0 | 6 | +8,44 | 6/6 | 0,016 | entra a los modelos 1 y 2 | 06-dic |
| — | 0 + menos3 (`campos_quitar`) | `comp02bf_wf202106_menos3` | 0 | 6 | +3,89 | 6/6 | 0,016 | descartado en walk-forward (sección 5.1) y en el stepwise (sección 4.2) | 06-dic |
| exploratorio | 0 + `bo_ranking: 6` | `comp02bf_bor6_base` | 0 | 5 | +1,21 | 5/5 | — | no decide; el paso 3 no se corrió | 05-dic |
| — | EPIC (otro workflow) | `comp02epic_f202106` | 15B_baseline | 6 | −0,41 | 3/6 | — | no entra en el stepwise (sección 4.2) | 07-dic |
| modelo 2 | base + fe78 + sinint (`campos_quitar: ["internet"]`) | `comp02bf_wf202106_sinint` | base + fe78 | 6 | +2,25 | 6/6 | 0,016 | entra al modelo 2, el que se entrega | 07-dic |

En los pasos 1a y 1b, con Holm sobre 2 pasaban los dos (p = 0,016 < 0,025); por la regla de la
sección 4 se hubiera adoptado `lineal_invertido`, de mayor mediana. El walk-forward (sección 4.1)
reemplazó esa decisión. El paso 2 se corrió sobre el baseline porque `exp_invertido` quedó descartado.

## 6. Producción
- Modelo seleccionado: modelo 2, ensamble de baseline + fe78 + sinint. Cada componente con las 6 primigenias y 30
  semillas finales por primigenia (generadas desde la primigenia): 18 corridas.
- BO nueva ("nuevo dataset, nueva BO"): cada corrida hace su propia BO (12
  evaluaciones, 70/30) sobre 201901-202106, sin `bo_reutilizar`. Entrenamiento final 201901-202106,
  gap 202107, predicción 202108.
- Modo producción: perilla `produccion: true`. No calcula ganancia, AUC ni curvas (202108 no tiene
  clase) y guarda las probabilidades de 202108 por semilla y promediadas, con `numero_de_cliente`.
- Script y yamls: `produccion/bf-nuevo.R` (con `produccion: false` reproduce a `bf-nuevo/bf-nuevo.R`),
  `produccion/prod_base.yaml`, `produccion/prod_fe78.yaml` y `sinint/prod_sinint.yaml`
  (`sinint/bf-nuevo.R` es copia idéntica de `produccion/bf-nuevo.R`). Carpetas
  `comp02bf_prod_<componente>_<primigenia>`.
- Ensamble (`produccion/ensamble_produccion.R`, con `source()` desde la raíz del proyecto): controla
  `resumen.csv` (`produccion` TRUE, 30 semillas) y que todas las corridas tengan los mismos clientes;
  promedia las 30 semillas dentro de cada corrida, las 6 primigenias dentro de cada componente y los 3
  componentes con igual peso. Ordena por probabilidad (desempate por `numero_de_cliente`, para que el
  archivo sea idéntico en cada corrida). Diagnóstico: Spearman entre componentes y clientes en común
  en el top. Escribe en `competencia02/entrega/<etiqueta>/` las probabilidades ordenadas y un archivo
  por corte (9.000 a 15.000 cada 500), con control de enteros sin notación científica y md5 en el log.

## 7. Infraestructura
- Máquinas: Mac mini (M5 Pro, 64 GB) con `num_threads` 6, y VM GCP n2-highmem-16 (16 vCPU, 128 GB)
  con `num_threads` 0. 
- Tiempos por corrida (VM n2-highmem-16 salvo indicación):

  | Corrida | BO | Por semilla final | Total |
  |---|---|---|---|
  | baseline, screening (10 semillas) | ~95 min | ~18-19,5 min | ~4,5-5,5 h |
  | baseline, Mac mini 6 hilos | ~105-110 min | ~28-29,6 min | ~5,7 h (10 semillas); ~17 h (30) |
  | fe78 | ~160 min | ~29-31 min | ~18 h (30 semillas) |
  | sinint | ~95 min | ~21,5 min | ~12 h (30 semillas) |
  | EPIC | ~100-110 min | 128 semillas en ~15 min | ~2-2,3 h |

- Lanzador para VM: `lanzar_comp02.sh <script> <yaml> <primigenia1> ... <primigeniaN>`. Corre las
  primigenias en serie, saltea las que ya tienen `resumen.csv`, mide tiempo y RAM con
  `/usr/bin/time -v`, sube resultados y logs al bucket, avisa por ntfy y apaga la VM si todo terminó
  bien (`APAGAR=no` la deja prendida). `sinint/correr_sinint.sh` prepara una VM nueva (código,
  dataset, BO del Exp 15B) y encadena el chequeo en 202106 con la producción. En la Mac:
  `nohup caffeinate -i` y `/usr/bin/time -l`.
- Requisitos: `~/exp_comp02` tiene que existir antes de lanzar (`mustWork = TRUE`); `bf-nuevo.R` lee
  `config-bf.yaml`, que tiene que existir aunque se pase otro yaml por argumento. No editar el script
  mientras corre: Rscript lo lee de a partes.
- La producción se repartió en la Mac mini y 5 VM (3 primigenias por máquina) para terminar en ~2 días.
- Resultados en `exp_comp02/`; las corridas recicladas del Exp 15B, en `github/exp/`.

## 8. Limitaciones
- El modelo 2 elige sus componentes solo en 202106: sinint no tiene walk-forward, y la mejora del
  modelo 2 sobre el modelo 1 (+1,3 M de mediana) está estimada en el mismo mes en que se eligió.
- Las 78 FE del Grupo A se seleccionaron con un filtro de canaritos en 202106: su mejora puede estar
  sobreestimada.
-   Para producción se había decidido (06-dic) que la BO validara en un mes posterior, con las
  ventanas de EPIC corridas dos meses (train 201901-202104, validate 202106, train_final
  201901-202106, future 202108). No se aplicó: los yamls de producción de `bf-nuevo.R` quedaron con
  train 201901-202106 y `validate: [202106]`, pero el script no usa el campo `validate` (lo lee y la
  BO valida en el fold 2 de la partición 70/30). El error no se verificó antes de lanzar y las 18
  producciones de base, fe78 y sinint corrieron con la BO al 30 % al azar sobre 201901-202106. 
- Con 6 primigenias el Wilcoxon exacto tiene p mínimo 1/64 = 0,016 (unilateral): solo se detectan
  efectos consistentes en casi todas las primigenias. El stepwise no corrige por comparaciones
  múltiples.
- El walk-forward reutiliza la BO del Exp 15B (201901-202104): en 202104 y 202105 los hiperparámetros
  se eligieron con datos que llegan hasta el mes a predecir. Afecta a 3 hiperparámetros y es igual
  para el baseline y los candidatos.

## 9. Experimentos futuros
- sinint en walk-forward (202105 y 202104), solo y como componente del ensamble: es el único
  componente del modelo entregado sin prueba fuera de 202106.
- sinint + fe78 sin el baseline (descriptivo de la sección 4.2, 6/6 y +3,3 M en 202106): ver si se
  sostiene en walk-forward antes de considerarlo.
- fe78 y sinint en un mismo modelo (`fe_intrames: true` y `campos_quitar: ["internet"]`) en lugar de
  ensamblarlos: el FE intrames no usa `internet`, así que se pueden combinar.
- Stepwise del ensamble en walk-forward: repetir la selección en 202105 y 202104 para ver si elige los
  mismos componentes. En 202106, las combinaciones con `lineal_invertido` están entre las de mayor
  mediana (descriptivo), pero `lineal_invertido` solo cayó en walk-forward.
- Entrenar desde 202010: las variables de menos3 cambian de definición en ese mes y el entrenamiento
  mezcla los dos regímenes.
- Corte de envíos: fuera de 202106 el máximo cae en menos envíos (mediana 8.592 frente a 12.598).
  Elegir el corte con el walk-forward, o como proporción de clientes en vez de un número fijo.
- `bo_ranking: 6` y `kmaldicion` sobre el modelo final; confirmación con primigenias nuevas.
- BO de producción validando en un mes posterior (train 201901-202104, validate 202106), como
  estaba decidido y como hace EPIC: `bf-nuevo.R` ignora el campo `validate` y su BO valida en un
  30 % al azar de los meses de entrenamiento. Requiere cambiar el script y comparar contra la
  producción actual.

## 10. Entrega final
- Corte: (a completar), elegido desde los envíos en el máximo (modelo 2 en 202106, mediana 12.756;
  modelo 1 fuera de 202106, mediana 8.592).
- Archivo entregado: `monzon.csv` (copia de `ENTREGA_<etiqueta>_202108_c<corte>.csv`); filas y md5:
  (a completar).
- Para reproducir: correr las 18 producciones con
  `bash lanzar_comp02.sh produccion/bf-nuevo.R produccion/<yaml> <primigenias>` (sinint con
  `sinint/correr_sinint.sh`), bajar las carpetas a `exp_comp02/` y correr
  `source("competencia02/produccion/ensamble_produccion.R")`.
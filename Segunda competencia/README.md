# Segunda competencia: selección stepwise de experimentos con perillas

## 1. Objetivo
Construir la configuración final para predecir 202108 (entrega: miércoles 09-dic-2026, 23:59)
incorporando de a uno los experimentos con efecto positivo en ganancia, cada uno controlado por una
perilla del archivo de configuración. La decisión se toma por ganancia, no por AUC, y desde el 04-dic
exige consistencia en walk-forward.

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
- La rama wf-rare se da de baja; su paso 0 y las correcciones F1-F2 quedan en la sección 10.

## 3. Perillas
Cada perilla es un campo del bloque `training:` de `config-bf.yaml`. Su valor por defecto reproduce
el 15B_baseline.

| Perilla | Valores (defecto en negrita) | Etapa | Evidencia previa | Estado |
|---|---|---|---|---|
| `pesos` | **`ninguno`** \| `exp_invertido` \| `lineal_invertido` | Entrenamiento (BO y final); validación y 202106 sin pesos | `exp_invertido`: Exp 15B, +7,17 M, 10/10, p Holm 0,006. `lineal_invertido`: Exp 15B, 10 primigenias, sin Holm en el diseño original (exploratorio) | descartada: `exp_invertido` no se sostiene en walk-forward (L. Pasquini, otro grupo); `lineal_invertido` cae fuera de 202106 (sección 7.1) |
| `vida_media` | **6** | Solo con `exp_invertido` | Fijada a priori en Exp 15B | — |
| `fe_intrames` | **`false`** \| `true` | Después de data quality y antes de los lags/deltas | Grupo A (García-Parisi y Roel), v3: 78 FE seleccionadas vs baseline 6/6, p = 0,016, mediana +4,62 M | componente del modelo final (fe78); walk-forward completo el 07-dic, se queda (sección 6) |
| `campos_quitar` | **vacío** \| `["internet", "tmobile_app", "cmobile_app_trx"]` (menos3) \| `["internet"]` (sinint) | Después de data quality y antes del FE | Grupo "atributos que restan", Experimento 23: 501.215.000 contra baseline 500.005.000 | menos3 no entra: cae fuera de 202106 (sección 7.1); sinint entra al modelo final (sección 6.3) |
| `bo_ranking` | **1** \| 6 | Entrenamiento final: fila de `BO_log.txt` (ordenado por AUC) que se usa | G. Denicolay, J-Clase 16. Réplica exploratoria sobre el baseline (sección 4.1): fila 6 5/5, mediana +1,21 M | el paso 3 no se corrió; en producción queda en 1 (a confirmar) |
| `kmaldicion` | **1** \| 3 (a confirmar) | BO: cuando una evaluación supera a la mejor hasta ese momento, se reentrena con k−1 semillas más de LightGBM y se registra la AUC mínima. Es el campo `bayesian: kmaldicion` del yaml; no requiere cambios al script | Corrección de la maldición del ganador incluida en BF_nuevo; sin evidencia previa propia | no entra: en la réplica de `bo_ranking` ganó la fila 6 (regla de la sección 4.1) |
| `undersampling` | **0,10** | Entrenamiento | Exp undersampling | descartado: no dio en los experimentos colaborativos; queda en 0,10 |
| `peso_baja1` | a definir | Target | Exp target | descartado: no dio en los experimentos colaborativos |
| `ensamble` | a definir | Producción | Exp ensambles | descartado como perilla: no dio en los experimentos colaborativos. El modelo final es un ensamble de componentes elegido con el stepwise (sección 6.4) |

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

### 3.1 Perillas excluyentes
Los valores de una misma perilla son excluyentes por construcción (un campo, un valor).
- Meses: `pesos` (`exp_invertido` o `lineal_invertido`).
- Target: `peso_baja1` o redefinición del target.
- Selección de la fila de la BO: `bo_ranking` y `kmaldicion` no se prueban en el mismo paso.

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
- Orden de entrada: wf-rare contra BF_nuevo, `pesos` (`exp_invertido` y `lineal_invertido`), `fe_intrames` , `bo_ranking` , menos3, EPIC y sinint.
  Se frena cuando no quedan candidatos.

### 4.1 Cambios al protocolo (registrados antes de ver los resultados)
- Workflow: BF_nuevo en lugar de wf-rare (sección 2.1).
- Paso 1: se reciclan las corridas de Exp 15B (`Exp_15B_VM.R`, misma config) para 5 primigenias; 777781
  se corre con el mismo script.
- Paso 2: `fe_intrames` sobre `pesos: exp_invertido`, base elegida antes de cerrar el paso 1 por la
  evidencia previa del Exp 15B. Si el paso 1 no adopta `exp_invertido`, el paso 2 se rehace sobre la
  configuración que resulte.
- `bo_ranking` (fila 6, único valor, fijado antes de correr), en dos etapas:
  - Réplica exploratoria, en paralelo con el paso 2: `bo_ranking: 6` sobre el baseline
    (`pesos: ninguno`) contra 15B_baseline, con `bo_reutilizar` sobre los `BO_log.txt` de 15B_baseline.
    Reproduce en BF_nuevo el experimento propuesto por G. Denicolay. No decide, por eso no entra en
    Holm.
  - Paso 3 (decide): `bo_ranking: 6` sobre la configuración acumulada después del paso 2, con
    `bo_reutilizar` sobre los `BO_log.txt` de esa configuración (corridas del paso 2 si `fe_intrames`
    entra; 15B_exp_invertido si no) (a confirmar).
- Antes, `fe_intrames` iba después de `bo_ranking`; se invierte el orden porque `bo_ranking` es barato
  (solo entrenamiento final) y conviene probarlo sobre la configuración final.
- `kmaldicion` (registrada el 03-dic, antes de ver resultados de la réplica de `bo_ranking`): candidata
  condicionada.
  - Entra al stepwise solo si la réplica muestra que la fila 1 gana claramente (mediana de
    `bor6` − baseline negativa y a lo sumo una primigenia positiva): la BO elige bien y vale afinar la
    elección. Si gana la fila 6 o no hay diferencia, no se corre: el desajuste es de tamaño de modelo o
    de mes de validación, que la maldición no corrige.
  - Valor único k = 3 (a confirmar), fijado antes de correr; se compara contra la configuración
    acumulada, con BO nueva para las 6 primigenias (no admite `bo_reutilizar`).
  - Con 12 evaluaciones sin iteraciones bayesianas, los puntos evaluados no cambian: solo cambia la AUC
    registrada de las evaluaciones que fueron récord (~3 esperadas en 12) y, con ella, la fila elegida.
    En 444443 y 666667 las filas 1 y 2 difieren en menos de 0,0003 de AUC, pero las dos son modelos
    grandes (3.685-4.059 árboles).

### 4.2 Walk-forward (registrado el 04-dic, después de ver los pasos 1 y 2 en 202106)
- Motivo: hasta acá todas las decisiones se tomaban en 202106. `exp_invertido` ganó en 202106
  (paso 1a, 6/6) pero, según L. Pasquini (otro grupo), no se sostiene en walk-forward. Desde ahora
  un candidato entra al modelo final solo si también gana fuera de 202106.
- Ventanas: predecir 202104, 202105 y 202106. Cada ventana corre `train`, `validate`, `train_final`
  y `future` un mes hacia atrás y mantiene un mes de gap (p. ej., `future` 202105: `train_final`
  201901-202103, gap 202104). Yamls `bf-nuevo/wf<mes>_<brazo>.yaml`, `exp_name`
  `comp02bf_wf<mes>_<brazo>`.
- Hiperparámetros: `bo_reutilizar` sobre los `BO_log.txt` del Exp 15B (15B_baseline; 15B_lineal_invertido
  para `lineal_invertido`). 10 semillas finales y las 6 primigenias de screening.
- Candidatos: menos3 (`campos_quitar`), fe78 (`fe_intrames: true`) y `lineal_invertido`, cada uno
  contra el baseline de la misma ventana y primigenia. `exp_invertido` no se corre.
- Con pocos pares fuera de 202106 la decisión es descriptiva (cantidad de diferencias positivas y su
  tamaño), sin Wilcoxon.
- menos3 y fe78 no se combinan: el FE intrames usa `tmobile_app` y `cmobile_app_trx`, que menos3
  quita antes del FE.

## 5. Interacciones
- Ablación al final: "todo menos X" para cada perilla incorporada; la diferencia estima el aporte
  marginal de X con las demás activas.
- 2×2 opcional para pares sospechados de interactuar: base, A, B y A+B; interacción por primigenia =
  (A+B − A) − (B − base), con Wilcoxon sobre ese vector.

## 6. Confirmación y entrega
- Modelo final (decidido el 06-dic): ensamble de baseline y fe78, promediando las probabilidades por
  `numero_de_cliente`. Cada componente con las 6 primigenias de screening y 30 semillas finales
  (generadas desde la primigenia, igual que las 10 del screening). El 07-dic se suma sinint como
  tercer componente con igual peso: modelo final base + fe78 + sinint (sección 6.3).
- BO nueva en producción ("nuevo dataset, nueva BO", G. Denicolay): cada corrida de producción hace su
  propia BO (12 evaluaciones, 70/30) sobre 201901-202106, sin `bo_reutilizar`. Entrenamiento final
  201901-202106, gap 202107, predicción 202108.
- Respaldo: baseline solo, si fe78 no se sostiene cuando se complete su walk-forward. Criterio
  (registrado el 07-dic, antes de ver fe78 en 202104 más allá de 333331): fe78 sale del modelo final si,
  con los 6 pares de 202104, base + fe78 pierde contra base en 4 o más primigenias y la mediana de
  B − A es negativa. Si no, se queda. Si para el martes 08-dic 12:00 no están los 6 pares, se decide
  con los que haya. Decisión descriptiva, como el resto del walk-forward (sección 4.2); el Wilcoxon
  del log es solo referencia. Con sinint en el modelo, si fe78 sale el modelo final queda base + sinint.
  - Resultado (07-dic, 19:32): con 4 de 6 pares de 202104, base + fe78 gana en 3 (333331 +6,50;
    444443 +1,29; 555557 +2,22; 666667 −2,15), mediana +1,75 M (Wilcoxon de referencia p = 0,19). Con
    1 derrota y 2 pares pendientes (121313 y 777781) no puede llegar a 4: **fe78 se queda**, sin esperar
    al martes. Walk-forward de fe78: 202106 6/6 (mediana +6,76 M), 202105 4/6 (+2,30 M), 202104 3/4
    (+1,75 M).
  - Envíos en el máximo de base + fe78: mediana 9.567 en los 16 pares del walk-forward (rango
    7.982-13.346), contra 12.598 en 202106. A considerar para el corte de la entrega.
- Más de 10 semillas finales: evidencia de la cátedra y del grupo de ensambles (de 480,1 M con 10
  semillas a 490,5 M con 64).
- Modo producción: perilla `produccion: true` en el yaml de `bf-nuevo.R`. Con la perilla activa, no
  calcula ganancia, AUC ni curvas (202108 no tiene clase) y guarda las probabilidades de 202108 por
  semilla y promediadas, con `numero_de_cliente`. Carpetas: `comp02bf_prod_base_<primigenia>` y
  `comp02bf_prod_fe78_<primigenia>`.
- Ensamble y entrega: `produccion/ensamble_produccion.R` (listo el 06-dic; se corre con `source()`
  desde la carpeta raíz del proyecto cuando estén las 12 corridas en `exp_comp02/`). Lee
  `prob_202108_ensamble.csv` de cada corrida y controla `resumen.csv` (`produccion` TRUE, 30 semillas)
  y que todas tengan los mismos clientes. Promedia las primigenias dentro de cada componente y los
  componentes con igual peso, y ordena por probabilidad (desempate por `numero_de_cliente`, para que el
  archivo sea idéntico en cada corrida). Diagnóstico: Spearman entre componentes y clientes en común en
  el top. Escribe en `competencia02/entrega/<etiqueta>/`:
  - las probabilidades ordenadas;
  - un archivo por corte de la grilla (9.000 a 15.000 cada 500);
  - `ENTREGA_<etiqueta>_202108_c<corte>.csv`, con control de enteros sin notación científica y su md5
    en el log.

  Con `componentes <- "comp02bf_prod_base"` arma el respaldo. Reutiliza la escritura de la sección 8
  de `Primera competencia/primera_competencia.R`.
- Formato del archivo de entrega (el de la primera competencia): `.csv` solo con `numero_de_cliente`,
  sin encabezado, entre 8.000 y 15.000 filas, ids enteros (sin notación científica: 48000000 y
  31100000). Reglas y bot de la segunda competencia: no publicados al 06-dic.
- Reglas de entrega (G. Denicolay, Zulip, canal "Utima Competencia", 07-dic; reemplazan lo anterior
  donde difieren):
  - Vence el miércoles 09-dic a las 23:59:59. Individual o en grupo de dos.
  - Archivo `monzon.csv`: lista de `numero_de_cliente`, un registro por línea, "seguramente entre
    8.500 y 14.000 registros". Solo clientes con `foto_mes` = 202108 (los de otros meses se borran).
    `ensamble_produccion.R` escribe `ENTREGA_<etiqueta>_202108_c<corte>.csv`: copiar el elegido
    como `monzon.csv`.
  - Se entrega por mensaje privado de Zulip a José Saint Germain, Silvana Contreras y Gustavo
    Denicolay, con el archivo adjunto.
  - No hay leaderboard ni feedback antes del cierre ("usted ya tuvo todo el walk forward validation a
    su disposición"). El chequeo de sinint + fe78 en el leaderboard (sección 6.3) queda sin efecto.
- Corte de envíos: entrega con un solo archivo. El corte sale de los envíos en el máximo (~12.000;
  modelo final en 202106, mediana 12.756), dentro de 8.500-14.000.
- Durante el walk-forward, la Mac mini corre `bf-nuevo/bf-nuevo.R` desde iCloud. Los cambios de
  producción se hacen en `competencia02/produccion/` (copia de `bf-nuevo.R` y `fe_intrames_grupoA.R`
  del 06-dic, más los yamls `prod_base.yaml` y `prod_fe78.yaml`). La carpeta está a la misma
  profundidad que `bf-nuevo/`, así que las rutas relativas de los yamls no cambian. Se lanza con
  `bash lanzar_comp02.sh produccion/bf-nuevo.R produccion/<yaml> <primigenias>`. Cuando la Mac termina,
  `produccion/bf-nuevo.R` reemplaza a `bf-nuevo/bf-nuevo.R`: con `produccion: false` reproduce al
  actual, así que sigue siendo un solo script.
- **No editar `produccion/bf-nuevo.R` ni `produccion/config-bf.yaml` desde el lunes 07-dic de madrugada
  hasta que la Mac mini termine su producción (miércoles 09-dic ~04:00-06:00).** La Mac corre la
  producción del baseline desde esa carpeta de iCloud, y Rscript lee el script de a partes: editarlo
  durante una corrida la rompe (pasó con `wf202105_base_333331`). Cualquier corrección va antes.
- `produccion/config-bf.yaml` es la versión para la Mac: copia de `prod_base.yaml` con `num_threads` 6.
  El loop de la Mac le pasa `config-bf.yaml` como argumento (no `prod_base.yaml`, que tiene
  `num_threads` 0 y pisaría al anterior). `prod_base.yaml` y `prod_fe78.yaml` quedan con `num_threads` 0
  para las VM. `produccion/` ya está en el bucket (06-dic, 11:15): no volver a subir la carpeta
  entera, para no llevar `config-bf.yaml` a las VM. Si hay que corregir algo para las VM, se sube solo
  ese archivo.
- Confirmación con 6 primigenias nuevas: no entra por tiempo (a confirmar).
- No hay leaderboard (reglas del 07-dic).
- Requisitos de la cátedra (PDF de la cursada): cierre el miércoles 09-dic a las 23:59; reproducible desde el
  dataset original, con semillas, en el repo público; aporte significativo sobre los notebooks de la
  cátedra; solución original. Reglas específicas y dataset final: todavía no publicados.

### 6.1 EPIC como tercer componente (registrado el 06-dic, 20:50, con 3 de 6 primigenias vistas)
- Workflow: `wf-epic.ipynb` (G. Denicolay, repo DMEyF_Exp_Colaborativos, rama wf-epic, commit ff7854c),
  extraído celda por celda en `wf-epic/wf-epic.R`. Data quality y lags y deltas de orden 1, 2 y 12
  (1.066 columnas). BO de 8 + 10 evaluaciones sobre `learning_rate` (0,1-1,5) y
  `min_sum_hessian_in_leaf` (escala log2, 1e-2 a 100). Cada evaluación es un semillerío de 32 modelitos
  de 32 árboles x 32 hojas, con `kmaldicion` 3, y la métrica es la ganancia suavizada en el mes de
  validación. 128 semillas finales. No quita variables ni meses del entrenamiento.
- Chequeo en 202106 (`config-epic.yaml`, `comp02epic_f202106_<primigenia>`): train 201901-202102,
  validate 202104, `train_final` 201901-202104, `future` 202106. Son los meses del notebook y los mismos
  de entrenamiento final y evaluación que el Exp 15B, así que la ganancia se compara directamente con
  15B_baseline.
- Cambios al notebook (marcados `[comp02]` en el script): argumentos `<yaml> <primigenia>` para
  `lanzar_comp02.sh`; rutas del yaml (se quitó la línea que fijaba la carpeta de datasets); límite de
  RAM con `unix::rlimit_as()` (`ulimit` no está en CRAN); `rm()` + `gc()` después de cada modelito de
  la BO (sin eso la RAM crece ~3,5 GB por semillerío y la corrida se cae por memoria hacia la
  evaluación 10-12); retoma sin falla si la corrida se corta durante el entrenamiento final;
  `resumen.csv` y `tiempos_ejecucion.csv`; modo producción. La lógica de modelado no cambia.
- Criterio de entrada: EPIC entra al ensamble si la mediana de su ganancia en 202106 sobre las 6
  primigenias de screening es ≥ 489,75 M, la mediana de 15B_baseline en las mismas 6 (493,73; 491,17;
  487,43; 488,34; 494,88; 486,90). Comparación descriptiva, sin Wilcoxon: es otro workflow, no una
  perilla sobre la configuración acumulada. Si no llega, se descarta y el modelo final sigue siendo
  baseline + fe78.
- Producción (`prod_epic.yaml`, `comp02epic_prod_<primigenia>`): perilla `modo_produccion: TRUE`, BO
  nueva con las ventanas del chequeo corridas dos meses (train 201901-202104, validate 202106,
  `train_final` 201901-202106, `future` 202108) y 128 semillas finales. Deja `prob_202108_ensamble.csv`
  (`numero_de_cliente`, `foto_mes`, `prob`) y `resumen.csv` (`produccion` TRUE, `semillas_finales` 128),
  con el mismo formato que `produccion/bf-nuevo.R`. Se corre en las 6 primigenias en la VM4, encadenada
  después del chequeo, aunque todavía no se sepa si EPIC entra: correrla no cambia el plan.
- Ensamble: si EPIC entra, se suma como tercer componente con igual peso que los otros dos (un tercio
  cada uno; a confirmar). `ensamble_produccion.R` tiene que aceptar primigenias y semillas finales por
  componente (hoy exige 30 semillas y la misma lista de primigenias para todos).

### 6.2 Plan del lunes 07-dic: ensambles en walk-forward y decisión de menos3 (registrado el 06-dic, 21:30)
- Pregunta: si sumar un componente mejora el ensamble fuera de 202106, no si el componente le gana
  solo al baseline. Lo que se entrega es el ensamble.
- Ensambles por mes y primigenia (promedio simple de probabilidades, igual que en producción):
  A = baseline; B = baseline + fe78; C = baseline + fe78 + menos3. Diferencias pareadas B − A
  (fe78) y C − B (menos3), con cantidad de pares positivos y Wilcoxon exacto, en 202106 y 202105. En
  202104, hasta que esté fe78: baseline + menos3 contra baseline.
- Datos: `prob_<mes>_por_semilla.rds` de cada corrida es una matriz (clientes del mes × semillas
  finales) sin `numero_de_cliente` ni clase, con las filas en el orden de `dfuture` (dataset ordenado
  por `numero_de_cliente, foto_mes`; fe78 y menos3 no reordenan filas). La ganancia por fila se
  recupera invirtiendo el orden de `curva_ganancia.csv`, como en `analisis/ensamble_primigenias.R`, y
  se controla que sea idéntica en todas las corridas (mismas filas). No se abre el dataset.
- Cuándo están los datos: 202106 y 202105 completos para las tres variantes el 07-dic ~00:00 (fe78
  202105 777781 en big-2 ~23:00; baseline 202105 777781 en la VM3 ~23:30-00:00); baseline 202104
  completo el 07-dic ~01:00-03:00 (Mac mini); fe78 202104 completo el martes 08-dic ~08:00 (big-2,
  ~5,5 h por primigenia).
- Pasos del lunes:
  1. A la mañana, bajar del bucket a `exp_comp02/` las corridas de walk-forward de fe78 (202106 y
     202105) y de baseline 202105 que no están locales. menos3 ya está local (18 corridas, bajadas el
     06-dic).
  2. Script nuevo `analisis/ensamble_walkforward.R` (a armar de a un bloque), reutilizando
     `cargar_primigenia()` de `ensamble_primigenias.R`.
  3. Decidir menos3 a más tardar el lunes ~12:00. Criterio: a fijar antes de correr el análisis.
  4. Si entra: `produccion/prod_menos3.yaml` (copia de `prod_base.yaml` con `campos_quitar`
     `internet`, `tmobile_app` y `cmobile_app_trx` y `exp_name` `comp02bf_prod_menos3`; el script no
     cambia) y 2 VMs nuevas, 3 primigenias cada una (~11 h por primigenia, ~34 h en total). Lanzamiento
     recomendado el lunes ~12:00 (termina el martes ~22:00, margen para relanzar una primigenia si se
     corta una spot); límite el martes ~05:00 (termina el miércoles ~15:00, sin margen). Sumar ~30-45
     min por VM para prepararla. Agregar el componente en `ensamble_produccion.R`.
  5. Cuando la VM4 termine EPIC: lanzar ahí la producción de fe78 de 666667 y 121313 (sección 8).
- El martes ~08:00, con fe78 202104 completo, se agrega B − A en 202104.

### 6.3 sinint: sacar solo `internet` (registrado el 07-dic, con las corridas terminadas y antes de ver resultados)
- Motivo: G. Denicolay (Zulip, J-Clase 16, "Lo que realmente funciona": "eliminar campo internet:
  Siiii"), medido en EPIC y 202106. menos3 sacaba `internet`, `tmobile_app` y `cmobile_app_trx` juntas
  y no informa sobre `internet` sola.
- sinint = baseline + `campos_quitar: ["internet"]` (perilla existente, sin cambios de código), en
  `competencia02/sinint/`. Solo 202106, sin walk-forward: `comp02bf_wf202106_sinint_<primigenia>`, BO
  reutilizada de 15B_baseline, 10 semillas finales, 6 primigenias de screening.
- Criterio: sinint entra al stepwise bidireccional de `analisis/ensamble_walkforward.R` como un
  candidato más (entrada con Wilcoxon exacto unilateral p < 0,05 sobre 6 pares, entra el de mayor
  mediana; salida con p ≥ 0,10). Va a producción si el modelo final del stepwise lo incluye.
- Si el stepwise elige componentes sin producción (menos3, `lineal_invertido`), se despliegan para el
  recuperatorio; la entrega del 09-dic usa los componentes del modelo que tengan producción.
- Descriptivo (no decide): (sinint + fe78) − (base + fe78), con sinint en lugar del baseline.
- Producción (`comp02bf_prod_sinint_<primigenia>`, BO nueva, 30 semillas) encadenada al chequeo en 2 VM
  (big-1: 333331, 444443, 555557; big-2: 666667, 121313, 777781), en curso desde el 07-dic 17:16-18:17.
  Se corta si sinint no entra.
- Resultado (07-dic, 19:04; log `analisis/logs/ensamble_walkforward.txt`): sinint entra en el paso 2
  del stepwise sobre base + fe78 (6/6, mediana +2,25 M, rango +0,11 a +4,21, p = 0,016; único que
  pasa). Ninguno sale (fe78 p = 0,047; sinint p = 0,016) y en el paso 3 no entra nada más. Modelo
  final: base + fe78 + sinint, mediana 499,92 M en 202106 (base + fe78: 498,59 M); envíos en el
  máximo, mediana 12.756. La producción de sinint sigue.
- Descriptivo: (sinint + fe78) − (base + fe78), 6/6, mediana +3,3 M (rango +2,70 a +5,09). No cambia
  el modelo final: se elegiría después de ver los resultados, no se comparó contra el modelo final y
  saca el baseline, el único componente con walk-forward. Si hay leaderboard, se arma también el
  archivo de sinint + fe78 y se mira como chequeo, no como criterio de selección.

### 6.4 Stepwise del ensamble (`analisis/ensamble_walkforward.R`)
- Unidad: ensamble por primigenia, promedio simple de las probabilidades de los componentes (cada uno ya
  promedia sus 10 semillas finales). Métrica: ganancia máxima suavizada en 202106, 6 pares.
- Arranca en el baseline, que queda fijo (no se evalúa su salida).
- Entrada: se prueba agregar cada componente ausente; entra el de mayor mediana de la diferencia
  (con − sin) entre los que tienen p < 0,05 (Wilcoxon exacto unilateral).
- Salida: en cada paso se mide el aporte de cada componente presente (ensamble con él − sin él); sale el
  de menor mediana entre los que tienen p ≥ 0,10. El umbral de salida es más alto para que un
  componente recién entrado no salga en el mismo paso.
- Para cuando ningún componente entra ni sale, o si el ensamble vuelve a una combinación ya visitada.
- Sin corrección por comparaciones múltiples: con 6 pares el p mínimo es 0,016 y Holm sobre 4-5
  candidatos no admitiría ninguno.
- Candidatos (07-dic): fe78, menos3, lineal, epic y sinint. Resultado: base + fe78 + sinint.
- La tabla de todas las combinaciones del log es descriptiva: elegir la mejor sobreestima la ganancia
  (selección y evaluación en el mismo mes).

## 7. Registro de pasos
| Paso | Configuración | Corridas | Comparada contra | n | Mediana Δ (M) | Positivas | p | Decisión | Fecha |
|---|---|---|---|---|---|---|---|---|---|
| 0 | BF_nuevo (`pesos: ninguno`) | `15B_baseline` | — | 6 | — | — | — | base | 03-dic |
| 1a | 0 + `pesos: exp_invertido` | `15B_exp_invertido` | 0 | 6 | +5,39 | 6/6 | 0,016 | pasaba en 202106; descartado (no se sostiene en walk-forward, sección 4.2) | 04-dic |
| 1b | 0 + `pesos: lineal_invertido` | `15B_lineal_invertido` | 0 | 6 | +6,89 | 6/6 | 0,016 | pasaba en 202106; descartado en walk-forward (sección 7.1) | 06-dic |
| 2 | 0 + `fe_intrames: true` (fe78) | `comp02bf_wf202106_fe78` | 0 | 6 | +8,44 | 6/6 | 0,016 | entra al modelo final; walk-forward en curso | 06-dic |
| — | 0 + menos3 (`campos_quitar`) | `comp02bf_wf202106_menos3` | 0 | 6 | +3,89 | 6/6 | 0,016 | no entra (walk-forward, sección 7.1) | 06-dic |
| 3 (ensamble) | base + fe78 + sinint (`campos_quitar: ["internet"]`) | `comp02bf_wf202106_sinint` | base + fe78 | 6 | +2,25 | 6/6 | 0,016 | entra al modelo final (sección 6.3) | 07-dic |
| exploratorio | 0 + `bo_ranking: 6` | `comp02bf_bor6_base` | 0 | 5 | +1,21 | 5/5 | — | no decide | 05-dic |
| 3 | acumulada + `bo_ranking: 6` | `comp02bf_p03_bor6` | acumulada tras el paso 2 | | | | | no se corrió | |

El paso 2 se corrió sobre el baseline y no sobre 1a, porque `exp_invertido` quedó descartado. En los
pasos 1a y 1b, con Holm sobre 2 pasaban los dos (p = 0,016 < 0,025); por la regla de la sección 4 se
hubiera adoptado `lineal_invertido`, de mayor mediana. El criterio de walk-forward (sección 4.2)
reemplazó esa decisión.

Paso 1, preliminar con 5 primigenias (sin 777781, no decide): exp_invertido 5/5, mediana +5,32 M;
lineal_invertido 5/5, mediana +5,13 M. Con n = 5 el p mínimo unilateral es 0,031 y no pasa Holm sobre 2.

### 7.1 Walk-forward (al 06-dic, 10:30)
Diferencia candidato − baseline en ganancia máxima suavizada (M), misma ventana y primigenia:

| Candidato | 202106 (n = 6) | 202105 | 202104 | Positivas fuera de 202106 |
|---|---|---|---|---|
| menos3 | 6/6, mediana +3,89 | 444443 −3,23; 555557 −8,31 | 333331 −2,17; 444443 −3,21 | 0/4 |
| `lineal_invertido` | 6/6, mediana +6,89 | 444443 −5,16; 555557 −7,65 | 333331 +3,97; 444443 −0,79 | 1/4 |
| fe78 | 6/6, mediana +8,44 | 444443 +6,82; 555557 −2,97 | en curso | 1/2 |

Baselines de walk-forward que faltan: 202105 (333331, 666667, 121313, 777781) y 202104 (555557, en
curso; 666667, 121313, 777781). 202105 333331 falló en la Mac porque `bf-nuevo.R` se editó durante la
corrida, y se vuelve a correr en una VM.

Decisiones del 06-dic:
- `lineal_invertido`: se frena su walk-forward y no entra. Fuera de 202106 pierde en 3 de 4 pares, y
  la única positiva (+3,97) es menor que la peor negativa (−7,65). Las corridas que faltan no se lanzan
  y esas máquinas pasan a los baselines que faltan.
- menos3: no entra (0/4 fuera de 202106; 0/5 desde el 06-dic con 202104 555557, −0,78). Las corridas de
  202104 se completaron como descriptivas (06-dic, 18:17). Se reevalúa como componente del ensamble
  (no contra el baseline solo) el lunes 07-dic (sección 6.2).
- Chequeo de distribución de las 3 variables de menos3 (`analisis/drift_menos3.R`, log en
  `analisis/logs/drift_menos3.txt`; agregados por mes, 06-dic). G. Denicolay (Zulip, J-Clase 16,
  "Epic") confirmó que son las variables que "al cambiar la distribución rompen muchas cosas", y que
  la peor para 202106 es `internet`.
  - Las 3 cambian de definición en 202010 y quedan estables después. `internet`: de ~6,5 % de ceros
    (202007-202009) a ~96-97 % desde 202010. `tmobile_app`: de ~35 % a ~95-97 %. `cmobile_app_trx`:
    de media ~40 (p90 ~115) a media ~0,7 (p90 1); desde 202010 sus ceros bajan de 33 % a 21 % (202108).
    Sin faltantes.
  - En 202106, 202107 y 202108 no hay un cambio nuevo: valores iguales a los de 202010-202105.
  - Lectura: el quiebre (201901-202009 frente a 202010 en adelante) está dentro del entrenamiento de
    todas las ventanas, incluida la producción de 202108. El walk-forward es una prueba válida para
    menos3, y el 6/6 de 202106 parece propio de ese mes. Se reevalúa con los 6 pares de 202105
    (06-dic a la noche) y los de 202104 (07-dic).
  - Alternativa no probada: entrenar desde 202010 (sacar los meses del régimen viejo), sin
    walk-forward ni máquina libre. Para EPIC, que usa lags de orden 12, el `lag12` de estas variables
    para 202108 cae en 202008 (régimen viejo).
- fe78: se completa su walk-forward. Es componente del modelo final (sección 6).
- `exp_invertido`: descartado sin correr el walk-forward (sección 4.2).

### 7.2 Chequeo de EPIC en 202106 (al 06-dic, 20:50)
Ganancia máxima suavizada en 202106 (M), 128 semillas finales, contra 15B_baseline de la misma
primigenia:

| Primigenia | EPIC | 15B_baseline | EPIC − baseline | Envíos en el máximo (EPIC) |
|---|---|---|---|---|
| 333331 | 489,46 | 493,73 | −4,27 | 10.495 |
| 444443 | 492,68 | 491,17 | +1,51 | 11.691 |
| 555557 | 483,42 | 487,43 | −4,01 | 12.672 |
| 666667 | en curso | 488,34 | | |
| 121313 | en curso | 494,88 | | |
| 777781 | en curso | 486,90 | | |

Con 3 de 6: 1/3 positivas, mediana de EPIC 489,46 M (umbral 489,75 M, sección 6.1). AUC en 202106
0,915-0,916. En 555557 la mejor evaluación de la BO fue la 1 (diseño inicial). Las 3 primeras corridas
se cayeron por memoria en la BO y se retomaron desde su `BO_log.txt` después del arreglo (sección 6.1).

Variantes del Exp 15B que no entran (descriptivo, contra exp_invertido, 5 primigenias):
vida media 3, 2/5 positivas, mediana −6,91 M; techo de `num_iterations` 5120, 0/5, mediana −1,38 M.

## 8. Infraestructura
- BF_nuevo sin FE: Mac mini (M5 Pro, 64 GB) con `num_threads` 6, ~340 min por corrida (BO 105 +
  final 235), RSS máx. 42 GB; GCP n2-highmem-16, ~270-330 min.
- BF_nuevo con FE (~1.150 columnas): solo VM n2-highmem-16 (128 GB), `num_threads` 0.
- `bo_reutilizar`: solo entrenamiento final, ~3-4 h por corrida.
- Tiempo por semilla final con `bo_reutilizar`: en VM n2-highmem-16, baseline y menos3 ~18 min, fe78
  ~29-31 min (RAM ~46 GB); en la Mac mini con 6 hilos, baseline ~28 min (con 18 hilos, ~44 min).
- Walk-forward y producción: VM n2-highmem-16 (spot y no spot) y la Mac mini.
- Producción con BO nueva, por primigenia: fe78 en VM ~18 h (BO ~160 min + 30 × ~31 min); baseline
  en VM ~11 h (BO ~95 min + 30 × ~19,5 min) o en la Mac ~17 h (BO ~110 min + 30 × ~29,6 min).
- Reparto de la producción (estado al 07-dic, 16:45). El baseline (respaldo) queda entero en máquinas
  que no se cortan (Mac mini y VM3):

  | Máquina | Producción | Estado al 07-dic 16:45 | Termina todo |
  |---|---|---|---|
  | Mac mini | baseline 333331, 444443, 555557 | 333331 terminada (07-dic ~12:00); 444443 en entrenamiento final (termina mar ~03:00) | mar ~18:00 |
  | VM3 (no spot) | baseline 666667, 121313, 777781 y después fe78 777781 (el baseline con `APAGAR=no`, fe78 apaga la VM) | baseline 666667 terminada (07-dic 09:27); 121313 en entrenamiento final (termina ~21:40) | mié ~03:00 |
  | big-3 (34.124.117.198, spot) | fe78 333331, 444443, 555557 (apaga la VM al terminar) | 333331 terminada (07-dic 14:51); 444443 en BO (termina mar ~08:30) | mié ~02:00 |
  | VM4 (34.130.53.223, no spot) | fe78 666667 y 121313, lanzado el 07-dic 15:39 (apaga la VM al terminar) | 666667 en BO, chequeo de producción OK (164.647 clientes de 202108 sin clase); termina mar ~09:40 | mié ~03:40 |
  | big-2 (spot) | sin producción: walk-forward de fe78 202104 (6 primigenias); apaga la VM al terminar | 333331, 444443 y 555557 terminadas; 666667 en curso (termina ~18:50) | mar ~05:15 |

  Toda la producción termina el miércoles 09-dic ~03:00-04:00 y la entrega queda ~09:00-10:00. big-1 se
  apagó sola al terminar menos3 (06-dic 18:17) y se reemplazó por big-3; sus 18 corridas de menos3
  están en `exp_comp02/`.
- La carpeta de resultados (`~/exp_comp02` en las VM) tiene que existir antes de lanzar: `bf-nuevo.R`
  la normaliza con `mustWork = TRUE` antes de crearla.
- `bf-nuevo.R` lee siempre `config-bf.yaml` antes del yaml del argumento: en cada máquina hay que
  copiar el yaml de la corrida como `config-bf.yaml` y dejar `num_threads` en 0 en la VM y en 6 en la
  Mac. No editar `bf-nuevo.R` mientras corre: Rscript lo lee de a partes.
- El lanzador acepta `APAGAR=no` para dejar la VM prendida al terminar.
- `kmaldicion` 3: con k = 3, ~6 entrenamientos extra en la BO (≈ +50 % de BO, +45-55 min por
  corrida); 6 corridas completas, ~32-39 h de VM.
- Lanzador para VM: `competencia02/lanzar_comp02.sh <script> <yaml> <primigenia1> ... <primigeniaN>`.
  Corre las primigenias una atrás de otra, saltea las que ya tienen `resumen.csv`, mide tiempo y RAM
  con `/usr/bin/time -v`, sube resultados y logs al bucket, avisa por ntfy y apaga la VM si al menos
  una corrida terminó bien y todo se subió. No sirve en la Mac (usar `nohup caffeinate -i` y
  `/usr/bin/time -l`).
- Resultados nuevos en `exp_comp02/`; las corridas recicladas del Exp 15B quedan en `github/exp/`.
- EPIC: VM4 n2-highmem-16 no spot, dedicada (chequeo y producción encadenados, lanzados el 06-dic a
  las 20:44). Por primigenia: BO ~100-110 min, 128 semillas finales ~15 min y predicción ~1,3 min,
  ~2 h en total (producción ~2,2 h, a confirmar); RSS máx. 79,5 GB. Requiere `lubridate` (la celda 37
  lo carga aunque el FE intra mes esté apagado; se instaló con `sudo` porque la carpeta de paquetes del
  sistema no es escribible) y no corre en la Mac (`/proc/meminfo`). La producción de las 6 primigenias
  terminó el lunes 07-dic (~2-2,3 h por primigenia; la VM se apagó sola antes de las 15:12) y está
  completa en el bucket y en `exp_comp02/` (`comp02epic_prod_<prim>`). Al reiniciarse, VM4 cambió de IP
  (34.130.53.223) y pasó a la producción de fe78.

## 9. Limitaciones
- La selección se hace mirando 202106: la mejora estimada en el screening está inflada por la
  elección (maldición del ganador); la confirmación con primigenias nuevas la corrige solo en parte,
  porque el mes de evaluación es el mismo.
- Las 78 FE del Grupo A se seleccionaron con un filtro de canaritos en 202106, el mismo mes de
  evaluación: su mejora puede estar sobreestimada.
- La BO de BF_nuevo optimiza AUC en un 30% al azar de los meses de entrenamiento, no ganancia en un
  mes posterior; `bo_ranking` explora ese desajuste con un solo valor.
- Con 6 primigenias el Wilcoxon exacto tiene p mínimo 1/64 = 0,016 (unilateral): solo se detectan
  efectos consistentes en casi todas las primigenias, y Holm admite como máximo 3 comparaciones.
- Las corridas del paso 0 y del paso 1 se hicieron en la VM y en la Mac mini con el mismo script; con
  la misma primigenia ambas dan la misma ganancia (15B_baseline_333331: 493.733.956 en las dos).
- El walk-forward reutiliza la BO del Exp 15B, entrenada con 201901-202104: en las ventanas 202104 y
  202105, los hiperparámetros se eligieron con datos que llegan hasta el mes a predecir o lo pasan.
  Afecta solo a 3 hiperparámetros y es igual para el baseline y los candidatos.
- Fuera de 202106 hay pocos pares por candidato (2 a 4 al 06-dic): las decisiones del walk-forward
  son descriptivas, sin test.
- Los criterios de walk-forward, la salida de `exp_invertido` y el modelo final se decidieron después
  de ver los resultados en 202106.
- EPIC no tiene walk-forward: su criterio de entrada se evalúa solo en 202106. Además, el umbral se
  fijó después de ver 3 de las 6 primigenias, y la comparación es contra otro workflow (BF_nuevo), sin
  test.

## 10. Antecedente: rama wf-rare (dada de baja)
- `wf-rare` (G. Denicolay, commits 0a07f79 y 627d09d, 19-nov-2026): BO 8 + 4 sobre `learning_rate` y
  `min_sum_hessian_in_leaf` con 32 árboles x 32 hojas, validación en 202104, 64 semillas finales.
- Correcciones aplicadas (paso 0): F1, el modelo final entrena con `train_final` (201901-202104);
  F2, `training_pct` 100. F3 (escalado de `min_sum_hessian_in_leaf`) quedó sin resolver.
- Paso 0 (`comp02_p00_base`, 6 primigenias, n2-highmem-16): mediana 486,2 M (rango 481,5-498,4 M);
  44-60 min por primigenia; pico de RAM 61-67 GiB. En la n2-standard-16 (64 GB) cortó por memoria.
- El paso 1 de wf-rare (`comp02_p01a_expinv`) quedó preparado y no se corrió.

## 11. Pendientes
- Baselines de walk-forward que faltan: 202105 777781 en la VM3 (07-dic ~00:00) y 202104 121313 y
  777781 en la Mac mini (07-dic ~01:00-03:00).
- Completar el walk-forward de fe78: 202105 777781 (06-dic ~23:00) y 202104 (martes 08-dic ~08:00).
  menos3: completo (18 corridas).
- Lunes 07-dic: análisis de ensambles en walk-forward y decisión de menos3 (sección 6.2).
- Producción con BO nueva: lanzada en las 4 máquinas (Mac mini, VM3, big-3 y VM4); termina el miércoles
  ~03:00-04:00 (sección 8).
- fe78 en 202104: decidido el 07-dic (se queda, sección 6). Los 2 pares que faltan (martes ~08:00) son
  solo descriptivos.
- EPIC: completar el chequeo en 202106 (666667, 121313, 777781) y aplicar el criterio de la sección
  6.1; producción de las 6 primigenias en la VM4; ajustar `ensamble_produccion.R` (primigenias y
  semillas por componente) y decidir el peso de EPIC en el ensamble.
- Análisis intermedio del walk-forward con todos los pares.
- Fila 6 de `bo_ranking` en producción (a confirmar).
- Resultados del 03-dic (undersampling, target, ensambles): descartados, no dieron en los experimentos colaborativos.

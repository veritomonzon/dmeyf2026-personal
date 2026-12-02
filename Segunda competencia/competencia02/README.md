# Segunda competencia: selección stepwise de experimentos con perillas

## 1. Objetivo
Construir la configuración final para predecir 202108 incorporando de a uno los experimentos con efecto positivo en ganancia, cada uno controlado por una perilla del archivo de configuración. La decisión se toma por ganancia, no por AUC.

## 2. Workflow base
- `wf-rare` (G. Denicolay, repo DMEyF_Exp_Colaborativos, commits 0a07f79 y 627d09d, 19-nov-2026).
- Desarrollo: entrenamiento 201901-202102, validación de la BO en 202104.
  Producción: entrenamiento 201901-202104, predicción y evaluación en 202106.
- BO: 8 + 4 evaluaciones sobre `learning_rate` (0,1-1,5) y `min_sum_hessian_in_leaf`
  (1-100); `num_iterations` = 32 y `num_leaves` = 32 fijos; métrica de la BO = ganancia
  máxima suavizada en 202104; `kmaldicion` = 3; `ksemillerio` = 32.
- Producción: 64 semillas, undersampling 0,10.

### 2.1 Correcciones aplicadas al workflow base (paso 0)
| # | Problema | Corrección |
|---|---|---|
| F1 | El modelo final entrena con `PARAM$train` (hasta 202102) y no con `train_final` | `dataset_train` se construye con `PARAM$train_final` (201901-202104); la BO sigue restringida a `PARAM$train` en la marca `training` (celda 29) |
| F2 | La BO entrena con el 70% (`fold == 1`); el 30% restante no se usa porque la validación es 202104 | `training_pct: 100` |
| F3 | `hp_conversion` escala solo por el cociente de undersampling, no por la cantidad de filas | (a confirmar) |
| — | Ejecución por línea de comandos | Bloque de argumentos: `Rscript wf-rare.R <yaml> <primigenia>`; `exp_name` = `exp_name` del yaml + `_<primigenia>`. Límite de RAM (`unix::rlimit_as`) solo en Linux |

## 3. Perillas
Cada perilla es un campo del bloque `training:` de `config-rare.yaml`. Su valor por defecto
reproduce el paso 0, de modo que un mismo `wf-rare.R` sirve para todos los pasos: en cada paso
se cambian la perilla y el `exp_name`. Cada carpeta de resultados guarda la copia del yaml con
que corrió.

| Perilla | Valores (defecto en negrita) | Etapa | Evidencia (Wilcoxon en ganancia) | Estado |
|---|---|---|---|---|
| `pesos` | **`ninguno`** \| `exp_invertido` \| `lineal_invertido` | Entrenamiento (BO y final); validación y 202106 sin pesos | `exp_invertido`: Exp 15B, +7,17 M, 10/10, p Holm 0,006. `lineal_invertido`: sin evidencia previa (exploratorio) | paso 1 |
| `vida_media` | **6** | Solo con `exp_invertido` | Fijada a priori en Exp 15B | — |
| `bo_ranking` | **1** \| 2 ... 12 | Entrenamiento final: fila de `BO_log.txt` (ordenado por métrica) que se usa | Sin Wilcoxon previo; G. Denicolay (J-Clase 16) muestra relación inversa entre ganancia en la BO y en 202106 (exploratorio) | pendiente |
| `fe_intrames` | **`false`** \| `true` | Preprocesamiento, después del FE histórico | Exp FE intrames: 6/6, IC95% 1,4-6 M | pendiente |
| `undersampling` | **0,10** | Entrenamiento | Exp undersampling (03-dic) | entra solo si es significativo |
| `peso_baja1` | a definir | Target | Exp target (03-dic) | entra solo si es significativo |
| `ensamble` | a definir | Producción | Exp ensambles (03-dic) | entra solo si es significativo |

Pesos por mes: se definen una vez sobre los meses de `train_final` y se normalizan a media 1
sobre las filas de entrenamiento. `exp_invertido`: peso 1 en el mes más viejo, se divide por 2
cada `vida_media` meses hacia lo reciente. `lineal_invertido`: peso n en el mes más viejo y 1 en
el más reciente. Como ambos se anclan en el mes más viejo, cada mes tiene el mismo peso crudo
en la BO y en el modelo final.

### 3.1 Perillas excluyentes
Los valores de una misma perilla son excluyentes por construcción (un campo, un valor).
- Meses: `pesos` (`exp_invertido` o `lineal_invertido`).
- Target: `peso_baja1` o redefinición del target.

## 4. Protocolo de decisión
- Métrica primaria: ganancia máxima suavizada del ensamble en 202106 (media móvil
  centrada de 1001 envíos sobre la ganancia acumulada). Se reporta también la cantidad de envíos.
- Primigenias de screening (6): 333331, 444443, 555557, 666667, 121313, 777781.
- Candidatos: experimentos con mayor ganancia en Wilcoxon pareado (pesos `exp_invertido`, FE intrames)
  y candidatos exploratorios declarados en la sección 3 (`lineal_invertido`, `bo_ranking`).
- Paso k: configuración acumulada + X contra configuración acumulada, pareado por primigenia
  (mismo workflow, mismas 6 primigenias).
- Entra X si la mediana de la diferencia es > 0 y p < 0,05. Con 6 pares equivale a 6/6 diferencias
  positivas (p = 0,016), o 5/6 con la negativa entre las dos de menor magnitud (p = 0,031 o 0,047).
  Con Holm sobre 2 comparaciones (paso 1), la de menor p necesita p < 0,025, es decir 6/6.
- Si un paso compara más de un valor de la misma perilla (paso 1: `exp_invertido` y
  `lineal_invertido`), se corrige por Holm sobre esas comparaciones. Si entran ambos, se adopta el
  de mayor mediana de la diferencia.
- Si X no entra, la configuración acumulada no cambia y se pasa a la perilla siguiente.
- Orden de entrada fijado a priori: `pesos`, `bo_ranking`, `fe_intrames` y luego los del 03-dic
  que resulten significativos.
- Se frena cuando no quedan candidatos.
- Regla fijada antes de ver los resultados del paso 1.

## 5. Interacciones
- Ablación al final: "todo menos X" para cada switch incorporado; la diferencia
  estima el aporte marginal de X con los demás activos.
- 2×2 opcional para pares sospechados de interactuar: base, A, B y A+B; interacción
  por primigenia = (A+B − A) − (B − base), con Wilcoxon sobre ese vector.

## 6. Confirmación
- Configuración final contra el baseline con 6 primigenias propias no usadas en el screening (a confirmar), primos en el rango 100003 < p < 999983.
- El leaderboard se usa como chequeo, no como criterio de selección.
- Entrega: reentrenar con los meses disponibles hasta 202106 y predecir 202108 (configuración de producción, a definir).

## 7. Registro de pasos
| Paso | Configuración | Comparada contra | n | Mediana Δ (M) | Positivas | p | Decisión | Fecha |
|---|---|---|---|---|---|---|---|---|
| 0 | wf-rare + F1 + F2 (`comp02_p00_base`) | — | 6 | — | — | — | base | 01/02-dic |
| 1a | 0 + `pesos: exp_invertido` | 0 | | | | | | |
| 1b | 0 + `pesos: lineal_invertido` | 0 | | | | | | |

Paso 0: ganancia máxima en 202106, mediana 486,2 M (rango 481,5-498,4 M).

## 8. Infraestructura
- VM de GCP n2-highmem-16 (16 vCPU, 128 GB), `num_threads` = 0. En la n2-standard-16 (64 GB) wf-rare
  no corre: las 3 primigenias probadas cortaron por memoria en la BO (segfault, exit 139).
- Paso 0 en la highmem: 44-60 min por primigenia (BO 42-53 min, FE ~1 min, entrenamiento final de
  64 semillas en pocos minutos); ~5,3 h la tanda de 6 primigenias. Pico de RAM (RSS) 61-67 GiB.
- La Mac mini (64 GB) queda descartada para wf-rare por memoria (a confirmar).
- Ejecución: `lanzar_comp02.sh <yaml> <primigenia1> ... <primigeniaN>` desde la carpeta `wf-rare/`.
  Corre las primigenias una atrás de otra (`Rscript wf-rare.R <yaml> <primigenia>`), saltea las que ya
  tienen `resumen.csv`, mide tiempo y RAM con `/usr/bin/time -v`, sube resultados y logs a
  `gs://<bucket>/comp02/exp/`, avisa por ntfy y apaga la VM si al menos una corrida terminó bien y
  todo se subió.
- La carpeta de resultados (`exp_comp02/`) tiene que existir antes de lanzar: el script la valida con
  `normalizePath(mustWork = TRUE)`.

## 9. Limitaciones
- La selección se hace mirando 202106: la mejora estimada en el screening está
  inflada por la elección (maldición del ganador); la confirmación con primigenias
  nuevas la corrige solo en parte, porque el mes de evaluación es el mismo.
- La evidencia previa de cada switch proviene de otros workflows (BF_nuevo) y debe
  reproducirse en wf-rare.
- Con 6 primigenias, el Wilcoxon exacto tiene p mínimo 1/64 = 0,016 (unilateral) o 2/64 = 0,031 (bilateral):
  solo se detectan efectos consistentes en casi todas las semillas, y no admite corregir por más de 3
  comparaciones unilaterales (Holm). Por eso se compara una perilla por paso.
- `pesos: lineal_invertido` y `bo_ranking` no tienen evidencia previa con Wilcoxon en ganancia; entran
  como candidatos exploratorios y se evalúan con la misma regla que el resto.

## 10. Pendientes
- Las 6 primigenias de confirmación (primos propios no usados en el screening).
- Lista de las 78 variables de FE intrames.
- Resultados del 03-dic (undersampling, target, ensambles).
- F3: criterio de escalado de `min_sum_hessian_in_leaf`.
- `bo_ranking`: reutilizar el `BO_log.txt` del paso anterior y correr solo el entrenamiento final (a definir).
- `resumen.csv`: agregar el `learning_rate` elegido y renombrar `auc_validacion_BO`, que guarda la ganancia de validación en 202104.
- Reglas de entrega de la segunda competencia (comisión jueves).

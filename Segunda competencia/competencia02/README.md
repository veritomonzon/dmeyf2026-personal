# Segunda competencia: selección stepwise de experimentos con switches

## 1. Objetivo
Construir la configuración final para predecir 202108 incorporando de a uno los experimentos con efecto positivo en ganancia, cada uno controlado por un switch on/off en el archivo de configuración. La decisión se toma por ganancia, no por AUC.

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
| F1 | El modelo final entrena con `PARAM$train` (hasta 202102) y no con `train_final` | Construir `dataset_train_final` con `PARAM$train_final` y usarlo en producción |
| F2 | La BO entrena con el 70% (`fold == 1`); el 30% restante no se usa porque la validación es 202104 | `training_pct: 100` |
| F3 | `hp_conversion` escala solo por el cociente de undersampling, no por la cantidad de filas | (a confirmar) |

## 3. Switches
Cada switch se define en el bloque `switches:` del config con `activo: true/false`
y sus parámetros. El nombre del experimento se arma a partir de los switches activos
y se guarda una copia de los switches en la carpeta de cada corrida.

| Switch | Etapa | Parámetros | Evidencia (Wilcoxon en ganancia) | Estado |
|---|---|---|---|---|
| `pesos_invertido` | Entrenamiento (BO y final), validación sin pesos | `vida_media` | Exp 15B: +7,17 M, 10/10, p Holm 0,006 | pendiente |
| `fe_intrames` | Preprocesamiento, después del FE histórico | `lista_variables` | Exp FE intrames: 6/6, IC95% 1,4-6 M | pendiente |
| `undersampling` | Entrenamiento | `p` | Exp undersampling (03-dic) | entra solo si es significativo |
| `peso_baja1` | Target | `w` | Exp target (03-dic) | entra solo si es significativo |
| `ensamble` | Producción | a definir | Exp ensambles (03-dic) | entra solo si es significativo |

### 3.1 Perillas excluyentes
Un solo switch activo por perilla; el script se detiene si hay dos activos.
- Meses: `pesos_invertido` o `sacar_pandemia`.
- Target: `peso_baja1` o redefinición del target.

## 4. Protocolo de decisión
- Métrica primaria: ganancia máxima suavizada del ensamble en 202106 (media móvil
  centrada de 1001 envíos sobre la ganancia acumulada). Se reporta también la cantidad de envíos.
- Primigenias de screening (6): 333331, 444443, 555557, 666667, 121313, 777781.
- Paso k: configuración acumulada + X contra configuración acumulada, pareado por primigenia.
- Entra X si la mediana de la diferencia es > 0 y el Wilcoxon pareado exacto
  unilateral da p < 0,05. Si el resultado es limítrofe, se agregan primigenias.
- Candidatos: solo experimentos que mostraron mayor ganancia con Wilcoxon pareado.
- Orden de entrada fijado a priori: pesos, FE intrames y luego los del 03-dic que resulten significativos.
- Se frena cuando no quedan candidatos.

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
| 0 | wf-rare + F1 + F2 | — | 6 | — | — | — | base | |
| 1 | | | | | | | | |

## 8. Infraestructura
Mac mini (`num_threads` = 6) y dos VM de GCP. Tiempo por corrida de wf-rare: (a medir con una corrida piloto).

## 9. Limitaciones
- La selección se hace mirando 202106: la mejora estimada en el screening está
  inflada por la elección (maldición del ganador); la confirmación con primigenias
  nuevas la corrige solo en parte, porque el mes de evaluación es el mismo.
- La evidencia previa de cada switch proviene de otros workflows (BF_nuevo) y debe
  reproducirse en wf-rare.
- Con 6 primigenias solo se detectan efectos consistentes en casi todas las semillas.

## 10. Pendientes
- Las 6 primigenias de confirmación (primos propios no usados en el screening).
- Lista de las 78 variables de FE intrames.
- Resultados del 03-dic (undersampling, target, ensambles).
- F3: criterio de escalado de `min_sum_hessian_in_leaf`.
- Reglas de entrega de la segunda competencia (comisión jueves).

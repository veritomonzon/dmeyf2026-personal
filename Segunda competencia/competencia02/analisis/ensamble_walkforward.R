# ============================================================
# ENSAMBLE DE COMPONENTES: STEPWISE EN 202106 Y WALK-FORWARD
# ============================================================
# Modelo 2: stepwise bidireccional (entrada y salida) sobre el ensamble en 202106, pareado por primigenia
# (entra el candidato con mayor mediana entre los que pasan Wilcoxon exacto unilateral p < 0,05).
# Modelo 1: baseline + fe78 contra baseline en walk-forward (202106, 202105 y 202104).
# Ensamble: promedio de las semillas de cada componente y luego promedio simple entre componentes.
# Metrica: ganancia maxima suavizada (media movil centrada de 1001 envios) y envios en el maximo.

rm(list = ls())

# ============================================================
# CARGA DE LIBRERIAS
# ============================================================
library(data.table)

# ============================================================
# PARAMETROS Y RUTAS
# ============================================================
dir_exp     <- "Segunda competencia/exp_comp02"
dir_15b     <- "Segunda competencia/github/exp"
dir_ana     <- "Segunda competencia/competencia02/analisis"
primigenias <- c(333331, 444443, 555557, 666667, 121313, 777781)
componentes <- c("base", "fe78", "menos3", "lineal", "epic", "sinint")
ventana     <- 1001   # media movil centrada, igual que en bf-nuevo.R y ensamble_primigenias.R

# carpeta de una corrida segun componente, mes y primigenia
# 202106: baseline y lineal_invertido salen del Exp 15B (Exp_15B_VM.R); EPIC del chequeo en 202106
carpeta_corrida <- function(comp, mes, prim) {
  if (comp == "base"   && mes == 202106) return(file.path(dir_15b, paste0("15B_baseline_", prim)))
  if (comp == "lineal" && mes == 202106) return(file.path(dir_15b, paste0("15B_lineal_invertido_", prim)))
  if (comp == "epic") return(file.path(dir_exp, paste0("comp02epic_f", mes, "_", prim)))
  file.path(dir_exp, paste0("comp02bf_wf", mes, "_", comp, "_", prim))
}

# ============================================================
# CARPETAS DE SALIDA Y LOG
# ============================================================
dir_logs   <- file.path(dir_ana, "logs")
dir_tablas <- file.path(dir_ana, "tablas")
dir.create(dir_logs,   showWarnings = FALSE, recursive = TRUE)
dir.create(dir_tablas, showWarnings = FALSE, recursive = TRUE)

sink(file.path(dir_logs, "ensamble_walkforward.txt"), split = TRUE)
cat("Corrida:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
    "| primigenias:", paste(primigenias, collapse = ", "), "\n")

# control: existen las 30 carpetas de 202106 (5 componentes x 6 primigenias)
existe_202106 <- sapply(componentes, function(comp)
  sapply(primigenias, function(prim) dir.exists(carpeta_corrida(comp, 202106, prim))))
rownames(existe_202106) <- primigenias
cat("\nCarpetas de 202106 presentes (TRUE = existe):\n")
print(existe_202106)
stopifnot(all(existe_202106))

# ============================================================
# FUNCIONES: CARGA DE CORRIDAS Y GANANCIA SUAVIZADA
# ============================================================
# generalizacion de cargar_primigenia() de ensamble_primigenias.R: recibe la carpeta y el mes
# prob_<mes>_por_semilla.rds: matriz (clientes del mes x semillas finales), filas en el orden de dfuture
# la ganancia de cada fila en el orden de dfuture se recupera invirtiendo el orden de curva_ganancia.csv
cargar_corrida <- function(carpeta, mes) {
  prob_sem <- readRDS(file.path(carpeta, paste0("prob_", mes, "_por_semilla.rds")))
  curva    <- fread(file.path(carpeta, "curva_ganancia.csv"))
  prob_ens <- rowMeans(prob_sem)
  orden    <- order(-prob_ens, method = "radix")   # mismo orden estable que setorder(-prob)
  stopifnot(nrow(curva) == length(prob_ens),
            isTRUE(all.equal(curva$prob, prob_ens[orden])))
  gan <- numeric(length(prob_ens))
  gan[orden] <- curva$gan
  list(prob        = prob_ens,
       gan         = gan,
       semillas    = ncol(prob_sem))
}

# igual que en ensamble_primigenias.R: ganancia acumulada ordenando por prob descendente,
# media movil centrada de `ventana` envios; se reporta el maximo y los envios en el maximo
ganancia_suave <- function(prob, gan, ventana) {
  orden <- order(-prob, method = "radix")
  acum  <- cumsum(gan[orden])
  suave <- frollmean(acum, n = ventana, align = "center", na.rm = TRUE)
  list(gan_max = max(suave, na.rm = TRUE), envios = which.max(suave))
}

# ============================================================
# CARGA Y ALINEACION DE 202106 (BASELINE, FE78, MENOS3, LINEAL)
# ============================================================
# EPIC tiene otro formato de salida y se carga en el bloque siguiente
comps_bf <- c("base", "fe78", "menos3", "lineal", "sinint")

pred_202106 <- lapply(primigenias, function(prim) {
  l <- lapply(comps_bf, function(comp) cargar_corrida(carpeta_corrida(comp, 202106, prim), 202106))
  names(l) <- comps_bf
  l
})
names(pred_202106) <- primigenias

# control: la ganancia por fila tiene que ser identica en las 30 corridas (mismas filas de dfuture, mismo orden)
# si falla, las filas no estan alineadas (en particular, 15B_* salio de Exp_15B_VM.R y no de bf-nuevo.R)
gan_202106 <- pred_202106[[1]]$base$gan
alineadas  <- sapply(pred_202106, function(p) sapply(p, function(x) identical(x$gan, gan_202106)))
cat("\nGanancia por fila identica a la de base_", primigenias[1], " (filas = componente):\n", sep = "")
print(alineadas)
stopifnot(all(alineadas))
cat("Clientes en 202106:", length(gan_202106), "| BAJA+2:", sum(gan_202106 > 0), "\n")

# ganancia individual de cada corrida en 202106 (referencia para el stepwise)
gan_corridas_202106 <- rbindlist(lapply(names(pred_202106), function(prim)
  rbindlist(lapply(comps_bf, function(comp) {
    x <- pred_202106[[prim]][[comp]]
    r <- ganancia_suave(x$prob, gan_202106, ventana)
    data.table(primigenia = prim, componente = comp, semillas = x$semillas,
               gan_max_M = round(r$gan_max / 1e6, 2), envios = r$envios)
  }))))
cat("\nGanancia por corrida en 202106:\n")
print(gan_corridas_202106)

# ============================================================
# CARGA Y ALINEACION DE EPIC EN 202106
# ============================================================
# prob_<mes>_por_iter_semilla.txt (wf-epic.R): numero_de_cliente, foto_mes, clase_ternaria,
# una columna por semilla final (iter<k>_sem<s>) y prob_final_<k> (promedio de las semillas finales)
# con mas de una posicion de BO_ranking hay mas de un prob_final_; se usa el primero (posicion 1 del ranking)
# se ordena por numero_de_cliente para replicar el orden de dfuture de bf-nuevo.R (un solo mes)
cargar_epic <- function(carpeta, mes) {
  archivo  <- file.path(carpeta, paste0("prob_", mes, "_por_iter_semilla.txt"))
  columnas <- names(fread(archivo, nrows = 0))
  col_prob <- grep("^prob_final_", columnas, value = TRUE)
  epic     <- fread(archivo, select = c("numero_de_cliente", "clase_ternaria", col_prob[1]))
  setorder(epic, numero_de_cliente)
  list(prob     = epic[[col_prob[1]]],
       baja2    = epic$clase_ternaria == "BAJA+2",
       semillas = sum(grepl("_sem", columnas)),
       col_prob = col_prob)
}

pred_epic <- lapply(primigenias, function(prim) cargar_epic(carpeta_corrida("epic", 202106, prim), 202106))
names(pred_epic) <- primigenias

# estructura: filas, semillas finales y columnas de probabilidad final de cada corrida
estructura_epic <- rbindlist(lapply(names(pred_epic), function(prim) {
  x <- pred_epic[[prim]]
  data.table(primigenia = prim, filas = length(x$prob), semillas = x$semillas,
             col_prob = paste(x$col_prob, collapse = ", "))
}))
cat("\nEPIC en 202106: estructura de las corridas\n")
print(estructura_epic)

# alineacion: mismas filas y BAJA+2 en las mismas posiciones que la ganancia de referencia
epic_alineada <- sapply(pred_epic, function(x)
  length(x$prob) == length(gan_202106) && identical(x$baja2, gan_202106 > 0))
cat("\nEPIC alineada con bf-nuevo (TRUE = mismas filas y misma clase):\n")
print(epic_alineada)

if (all(epic_alineada)) {
  for (prim in names(pred_epic)) {
    pred_202106[[prim]]$epic <- list(prob = pred_epic[[prim]]$prob, gan = gan_202106,
                                     semillas = pred_epic[[prim]]$semillas)
  }
  comps_202106 <- c(comps_bf, "epic")
  gan_epic <- rbindlist(lapply(names(pred_epic), function(prim) {
    r <- ganancia_suave(pred_epic[[prim]]$prob, gan_202106, ventana)
    data.table(primigenia = prim, gan_max_M = round(r$gan_max / 1e6, 2), envios = r$envios)
  }))
  cat("\nGanancia de EPIC por primigenia en 202106:\n")
  print(gan_epic)
} else {
  comps_202106 <- comps_bf
  cat("\nAVISO: EPIC no se alinea con bf-nuevo; queda fuera del stepwise (entra igual al ensamble final).\n")
}
rm(pred_epic)

# ============================================================
# STEPWISE FORWARD DEL ENSAMBLE EN 202106 (MODELO 2)
# ============================================================
# ensamble de una primigenia: promedio simple de las probabilidades de los componentes
# (cada componente ya promedia sus semillas finales); metrica: ganancia maxima suavizada
prims <- as.character(primigenias)

gan_ensamble <- function(prim, comps) {
  prob <- rowMeans(sapply(pred_202106[[prim]][comps], `[[`, "prob"))
  r    <- ganancia_suave(prob, gan_202106, ventana)
  data.table(primigenia = prim, gan_max_M = r$gan_max / 1e6, envios = r$envios)
}

# ganancia del mismo ensamble en las 6 primigenias
ganancias_combo <- function(comps) rbindlist(lapply(prims, gan_ensamble, comps = comps))

# stepwise bidireccional, pareado por primigenia, con Wilcoxon exacto unilateral sobre las 6 diferencias
# entrada: se prueba agregar cada componente ausente; entra el de mayor mediana entre los que tienen p < alfa_entrada
# salida: se mide el aporte de cada componente presente (ensamble con el menos ensamble sin el);
#         sale el de menor mediana entre los que tienen p >= alfa_salida. El baseline queda fijo
# alfa_salida > alfa_entrada para que un componente recien entrado no salga en el mismo paso
# con 6 pares no hay correccion por comparaciones multiples (Holm no admite p < 0,0125 con 4 candidatos)
alfa_entrada <- 0.05
alfa_salida  <- 0.10

# aporte de un componente: ganancia del ensamble con el menos ganancia del ensamble sin el, por primigenia
evaluar_aporte <- function(con, sin, tipo, comp) {
  d <- ganancias_combo(con)$gan_max_M - ganancias_combo(sin)$gan_max_M
  data.table(paso = paso, actual = paste(actual, collapse = " + "), tipo = tipo, componente = comp,
             positivas = sum(d > 0), mediana_dif_M = round(median(d), 2),
             min_dif_M = round(min(d), 2), max_dif_M = round(max(d), 2),
             p_wilcoxon = round(wilcox.test(d, alternative = "greater", exact = TRUE)$p.value, 4))
}

actual     <- "base"
visitados  <- "base"
pasos      <- list()
paso       <- 0

repeat {
  paso  <- paso + 1
  cambio <- FALSE
  cat("\nPaso", paso, "| ensamble actual:", paste(actual, collapse = " + "), "\n")

  # entrada
  ausentes <- setdiff(comps_202106, actual)
  if (length(ausentes) > 0) {
    tabla_ent <- rbindlist(lapply(ausentes, function(x) evaluar_aporte(c(actual, x), actual, "entrada", x)))
    print(tabla_ent)
    pasos[[length(pasos) + 1]] <- tabla_ent
    pasan <- tabla_ent[p_wilcoxon < alfa_entrada]
    if (nrow(pasan) > 0) {
      entra  <- pasan[which.max(mediana_dif_M), componente]
      actual <- c(actual, entra)
      cambio <- TRUE
      cat("Entra:", entra, "\n")
    }
  }

  # salida (el baseline no se evalua)
  presentes <- setdiff(actual, "base")
  if (length(presentes) > 0) {
    tabla_sal <- rbindlist(lapply(presentes, function(x) evaluar_aporte(actual, setdiff(actual, x), "salida", x)))
    print(tabla_sal)
    pasos[[length(pasos) + 1]] <- tabla_sal
    no_aportan <- tabla_sal[p_wilcoxon >= alfa_salida]
    if (nrow(no_aportan) > 0) {
      sale   <- no_aportan[which.min(mediana_dif_M), componente]
      actual <- setdiff(actual, sale)
      cambio <- TRUE
      cat("Sale:", sale, "\n")
    }
  }

  if (!cambio) break
  clave <- paste(sort(actual), collapse = " + ")
  if (clave %in% visitados) {
    cat("El ensamble volvio a una combinacion ya visitada: se frena el stepwise.\n")
    break
  }
  visitados <- c(visitados, clave)
}
fwrite(rbindlist(pasos), file.path(dir_tablas, "stepwise_202106.csv"))
cat("\nModelo 2 (stepwise bidireccional en 202106):", paste(actual, collapse = " + "), "\n")

# ============================================================
# SININT EN LUGAR DEL BASELINE (DESCRIPTIVO, NO DECIDE)
# ============================================================
# sinint + fe78 contra base + fe78, pareado por primigenia
d_reemplazo <- ganancias_combo(c("sinint", "fe78"))$gan_max_M - ganancias_combo(c("base", "fe78"))$gan_max_M
cat("\nsinint + fe78 contra base + fe78 en 202106 (descriptivo): positivas", sum(d_reemplazo > 0), "de 6",
    "| mediana", round(median(d_reemplazo), 2), "M | rango", round(min(d_reemplazo), 2), "a",
    round(max(d_reemplazo), 2), "M\n")

# ============================================================
# COMPARACION DE MODELOS EN 202106: GANANCIA Y ENVIOS EN EL MAXIMO
# ============================================================
modelos <- list(baseline = "base", modelo_1 = c("base", "fe78"), modelo_2 = actual)
tabla_modelos <- rbindlist(lapply(names(modelos), function(m)
  ganancias_combo(modelos[[m]])[, modelo := m]))
fwrite(tabla_modelos, file.path(dir_tablas, "modelos_202106_por_primigenia.csv"))

resumen_modelos <- tabla_modelos[, .(mediana_gan_M  = round(median(gan_max_M), 2),
                                     min_gan_M      = round(min(gan_max_M), 2),
                                     max_gan_M      = round(max(gan_max_M), 2),
                                     mediana_envios = median(envios),
                                     min_envios     = min(envios),
                                     max_envios     = max(envios)), by = modelo]
resumen_modelos[, componentes := sapply(modelo, function(m) paste(modelos[[m]], collapse = " + "))]
cat("\nModelos en 202106 (6 primigenias):\n")
print(resumen_modelos)

# ============================================================
# TODAS LAS COMBINACIONES CON BASELINE (DESCRIPTIVO, NO DECIDE)
# ============================================================
# elegir el maximo entre estas combinaciones sobreestima la ganancia (seleccion y evaluacion en el mismo mes)
otros  <- setdiff(comps_202106, "base")
combos <- c(list(character(0)),
            unlist(lapply(seq_along(otros), function(k) combn(otros, k, simplify = FALSE)),
                   recursive = FALSE))
tabla_combos <- rbindlist(lapply(combos, function(cc) {
  g <- ganancias_combo(c("base", cc))
  data.table(ensamble = paste(c("base", cc), collapse = " + "), n_componentes = 1 + length(cc),
             mediana_gan_M = round(median(g$gan_max_M), 2), min_gan_M = round(min(g$gan_max_M), 2),
             mediana_envios = median(g$envios))
}))
setorder(tabla_combos, -mediana_gan_M)
fwrite(tabla_combos, file.path(dir_tablas, "combinaciones_202106.csv"))
cat("\nCombinaciones con baseline en 202106 (descriptivo):\n")
print(tabla_combos)

# ============================================================
# WALK-FORWARD DEL MODELO 1: BASELINE + FE78 CONTRA BASELINE
# ============================================================
# B - A por primigenia en 202106 (ya cargado), 202105 y 202104
# en cada mes entran solo las primigenias con las dos corridas terminadas (fe78 202104 se completa el martes)
meses_wf <- c(202105, 202104)

wf_202106 <- cbind(data.table(mes = 202106, primigenia = prims),
                   ganancias_combo("base")[, .(gan_A_M = gan_max_M, envios_A = envios)],
                   ganancias_combo(c("base", "fe78"))[, .(gan_B_M = gan_max_M, envios_B = envios)])

wf_otros <- rbindlist(lapply(meses_wf, function(mes) {
  completas <- sapply(prims, function(p)
    all(file.exists(file.path(sapply(c("base", "fe78"), carpeta_corrida, mes = mes, prim = p),
                              "curva_ganancia.csv"))))
  rbindlist(lapply(prims[completas], function(p) {
    a  <- cargar_corrida(carpeta_corrida("base", mes, p), mes)
    b  <- cargar_corrida(carpeta_corrida("fe78", mes, p), mes)
    stopifnot(identical(a$gan, b$gan))   # control de alineacion: mismas filas en baseline y fe78
    ga <- ganancia_suave(a$prob, a$gan, ventana)
    gb <- ganancia_suave((a$prob + b$prob) / 2, a$gan, ventana)
    data.table(mes = mes, primigenia = p, semillas_A = a$semillas, semillas_B = b$semillas,
               gan_A_M = ga$gan_max / 1e6, envios_A = ga$envios,
               gan_B_M = gb$gan_max / 1e6, envios_B = gb$envios)
  }))
}))

wf <- rbindlist(list(wf_202106, wf_otros), fill = TRUE)
wf[, dif_M := gan_B_M - gan_A_M]
fwrite(wf, file.path(dir_tablas, "walkforward_modelo1_por_primigenia.csv"))
cat("\nWalk-forward del modelo 1 (A = base, B = base + fe78), por primigenia:\n")
print(wf[, .(mes, primigenia, semillas_A, semillas_B, gan_A_M = round(gan_A_M, 2), gan_B_M = round(gan_B_M, 2),
             dif_M = round(dif_M, 2), envios_A, envios_B)])

resumen_wf <- wf[, .(n              = .N,
                     positivas      = sum(dif_M > 0),
                     mediana_dif_M  = round(median(dif_M), 2),
                     min_dif_M      = round(min(dif_M), 2),
                     max_dif_M      = round(max(dif_M), 2),
                     p_wilcoxon     = if (.N > 1) round(wilcox.test(dif_M, alternative = "greater",
                                                                    exact = TRUE)$p.value, 4) else NA_real_,
                     mediana_envios_B = as.numeric(median(envios_B)),
                     min_envios_B   = min(envios_B),
                     max_envios_B   = max(envios_B)), by = mes]
fwrite(resumen_wf, file.path(dir_tablas, "walkforward_modelo1_resumen.csv"))
cat("\nWalk-forward del modelo 1, resumen por mes:\n")
print(resumen_wf)

# envios en el maximo del modelo 1 en todos los meses y primigenias (insumo para el corte de produccion)
cat("\nEnvios en el maximo del modelo 1, todos los meses (n =", nrow(wf), "): mediana",
    median(wf$envios_B), "| rango", min(wf$envios_B), "-", max(wf$envios_B), "\n")

# ============================================================
# CIERRE DEL LOG
# ============================================================
cat("\nFin:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "\n")
sink()



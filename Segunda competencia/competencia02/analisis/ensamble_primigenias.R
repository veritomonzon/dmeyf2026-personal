# ============================================================
# ENSAMBLE DE PRIMIGENIAS
# ============================================================
# Promedia las probabilidades en 202106 de las primigenias de un experimento
# (cada una ya promedia sus semillas finales) y calcula la ganancia maxima suavizada del ensamble.

rm(list = ls())

# ============================================================
# CARGA DE LIBRERIAS
# ============================================================
library(data.table)

# ============================================================
# PARAMETROS
# ============================================================
dir_exp     <- "Segunda competencia/exp_comp02"
prefijo     <- "comp02bf_bor6_base"
primigenias <- c(333331, 444443, 555557, 666667, 121313) #, 777781)
ventana     <- 1001   # media movil centrada, igual que en wf-rare.R y bf-nuevo.R
etiqueta_ens <- paste0("ensamble_", length(primigenias))

# ============================================================
# LOG DE LA CORRIDA
# ============================================================
dir_logs <- "Segunda competencia/competencia02/analisis/logs"
dir.create(dir_logs, showWarnings = FALSE, recursive = TRUE)
archivo_log <- file.path(dir_logs, paste0("ensamble_", prefijo, ".txt"))
sink(archivo_log, split = TRUE)
cat("Corrida:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "| prefijo:", prefijo,
    "| primigenias:", paste(primigenias, collapse = ", "), "\n")

# ============================================================
# CARGA Y ALINEACION DE PREDICCIONES
# ============================================================
# prob_202106_por_semilla.rds: matriz (clientes de 202106 x semillas finales: 64 en wf-rare, 10 en bf-nuevo), filas en el orden de dfuture
# la ganancia de cada fila en el orden de dfuture se recupera invirtiendo ese ordenamiento
cargar_primigenia <- function(prim) {
  carpeta  <- file.path(dir_exp, paste0(prefijo, "_", prim))
  prob_sem <- readRDS(file.path(carpeta, "prob_202106_por_semilla.rds"))
  curva    <- fread(file.path(carpeta, "curva_ganancia.csv"))
  prob_ens <- rowMeans(prob_sem)
  orden    <- order(-prob_ens, method = "radix")   # mismo orden estable que setorder(-prob)
  stopifnot(nrow(curva) == length(prob_ens),
            isTRUE(all.equal(curva$prob, prob_ens[orden])))
  gan <- numeric(length(prob_ens))
  gan[orden] <- curva$gan
  list(prob = prob_ens, gan = gan)
}

lista <- lapply(primigenias, cargar_primigenia)
names(lista) <- primigenias

# control: la ganancia por fila tiene que coincidir en todas las primigenias (mismo dfuture)
gan <- lista[[1]]$gan
stopifnot(all(sapply(lista, function(x) identical(x$gan, gan))))

cat("Clientes en 202106:", length(gan), "| BAJA+2:", sum(gan > 0), "\n")

# ============================================================
# GANANCIA SUAVIZADA: PRIMIGENIAS Y ENSAMBLE
# ============================================================
# # misma metrica que wf-rare.R y bf-nuevo.R: ganancia acumulada ordenando por prob descendente,
# media movil centrada de `ventana` envios; se reporta el maximo y los envios en el maximo
ganancia_suave <- function(prob, gan, ventana) {
  orden <- order(-prob, method = "radix")
  acum  <- cumsum(gan[orden])
  suave <- frollmean(acum, n = ventana, align = "center", na.rm = TRUE)
  list(gan_max = max(suave, na.rm = TRUE), envios = which.max(suave))
}

# ensamble: promedio simple de probabilidades de todas las primigenias
prob_ensamble <- rowMeans(sapply(lista, `[[`, "prob"))

fila_resultado <- function(nombre, prob) {
  r <- ganancia_suave(prob, gan, ventana)
  data.table(modelo = nombre, gan_max_M = r$gan_max / 1e6, envios = r$envios)
}

tabla <- rbindlist(c(
  lapply(names(lista), function(p) fila_resultado(p, lista[[p]]$prob)),
  list(fila_resultado(etiqueta_ens, prob_ensamble))
))

# control: el recalculo por primigenia tiene que coincidir con resumen.csv del script que genero la corrida
gan_resumen <- sapply(primigenias, function(p)
  fread(file.path(dir_exp, paste0(prefijo, "_", p), "resumen.csv"))$ganancia_maxima / 1e6)
stopifnot(isTRUE(all.equal(tabla[modelo != etiqueta_ens, gan_max_M], unname(gan_resumen))))
print(tabla[, .(modelo, gan_max_M = round(gan_max_M, 2), envios)])

mediana_prim <- median(tabla[modelo != etiqueta_ens, gan_max_M])
gan_ens      <- tabla[modelo == etiqueta_ens, gan_max_M]
cat("Mediana de las primigenias:", round(mediana_prim, 2), "M\n")
cat("Ensamble:             ", round(gan_ens, 2), "M",
    "| diferencia con la mediana:", round(gan_ens - mediana_prim, 2), "M\n")

# ============================================================
# CIERRE DEL LOG
# ============================================================
cat("Fin:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "\n")
sink()
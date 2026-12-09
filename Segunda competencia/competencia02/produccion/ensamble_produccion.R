# ============================================================
# ENSAMBLE DE PRODUCCION Y ARCHIVOS DE ENTREGA (202108)
# ============================================================
# Promedia las probabilidades en 202108 de las corridas de produccion (componentes x primigenias;
# cada corrida ya promedia sus 30 semillas finales), ordena por probabilidad descendente y escribe
# el archivo de entrega monzon.csv: solo numero_de_cliente, sin encabezado, corte_final filas.

rm(list = ls())

# ============================================================
# CARGA DE LIBRERIAS
# ============================================================
library(data.table)

# ============================================================
# PARAMETROS
# ============================================================
dir_exp      <- "Segunda competencia/exp_comp02"
componentes  <- c("comp02bf_prod_base", "comp02bf_prod_fe78", "comp02bf_prod_sinint")   # modelo 2
primigenias  <- c(333331, 444443, 555557, 666667, 121313, 777781)
mes_future   <- "202108"
corte_final  <- 12756              # envios en el maximo del modelo 2 en 202106 (mediana de 6 primigenias)
rango_envios <- c(8500, 14000)     # rango de registros indicado por la catedra
stopifnot(corte_final >= rango_envios[1], corte_final <= rango_envios[2])
etiqueta     <- paste0("ens_", paste(sub("comp02bf_prod_", "", componentes), collapse = "_"))
dir_entrega  <- "Segunda competencia/competencia02/entrega_final"

# ============================================================
# LOG DE LA CORRIDA
# ============================================================
dir_logs <- "Segunda competencia/competencia02/analisis/logs"
dir.create(dir_logs, showWarnings = FALSE, recursive = TRUE)
dir.create(dir_entrega, showWarnings = FALSE, recursive = TRUE)
archivo_log <- file.path(dir_logs, paste0("ensamble_produccion_", etiqueta, ".txt"))
sink(archivo_log, split = TRUE)
cat("Corrida:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "| componentes:", paste(componentes, collapse = ", "),
    "| primigenias:", paste(primigenias, collapse = ", "), "| corte final:", corte_final, "\n")

# ============================================================
# CARGA Y CONTROLES DE LAS PREDICCIONES
# ============================================================
# cada corrida de produccion deja prob_<mes>_ensamble.csv (numero_de_cliente, foto_mes, prob = promedio
# de sus 30 semillas finales) y resumen.csv (marca produccion = TRUE)
cargar_corrida <- function(componente, prim) {
  carpeta <- file.path(dir_exp, paste0(componente, "_", prim))
  archivo <- file.path(carpeta, paste0("prob_", mes_future, "_ensamble.csv"))
  if (!file.exists(archivo)) stop("Falta la corrida: ", archivo)
  resumen <- fread(file.path(carpeta, "resumen.csv"))
  stopifnot(isTRUE(resumen$produccion), resumen$semillas_finales == 30)
  dt <- fread(archivo, colClasses = list(integer = "numero_de_cliente"))
  stopifnot(identical(names(dt), c("numero_de_cliente", "foto_mes", "prob")),
            !anyNA(dt$prob), anyDuplicated(dt$numero_de_cliente) == 0,
            all(dt$foto_mes == as.integer(mes_future)))
  dt[, list(numero_de_cliente, componente = componente, primigenia = prim, prob)]
}

tb_prob <- rbindlist(lapply(componentes, function(cmp)
  rbindlist(lapply(primigenias, function(p) cargar_corrida(cmp, p)))))

# control: todas las corridas tienen exactamente los mismos clientes de 202108
n_corridas <- length(componentes) * length(primigenias)
conteo     <- tb_prob[, .N, by = numero_de_cliente]
stopifnot(all(conteo$N == n_corridas))
cat("Corridas leidas:", n_corridas, "| clientes de", mes_future, ":", nrow(conteo), "\n")

# resumen por corrida (solo agregados)
print(tb_prob[, list(clientes = .N, prob_media = round(mean(prob), 5), prob_max = round(max(prob), 5)),
              by = list(componente, primigenia)])

# ============================================================
# ENSAMBLE: PROMEDIO POR COMPONENTE Y ENTRE COMPONENTES
# ============================================================
# primero se promedian las primigenias dentro de cada componente y despues los componentes entre si,
# con igual peso (con 6 primigenias por componente equivale al promedio simple de las 18 corridas)
prob_componente <- tb_prob[, list(prob = mean(prob)), by = list(numero_de_cliente, componente)]
tb_ensamble     <- prob_componente[, list(prob = mean(prob)), by = numero_de_cliente]

# orden por probabilidad descendente; numero_de_cliente desempata, para que el orden (y el archivo de
# entrega) sea identico en cada corrida del script
setorder(tb_ensamble, -prob, numero_de_cliente)
tb_ensamble[, pos := .I]

cat("Ensamble:", nrow(tb_ensamble), "clientes | prob en el corte final (", corte_final, "envios):",
    round(tb_ensamble[pos == corte_final, prob], 5), "\n")

# ============================================================
# DIAGNOSTICO: ACUERDO ENTRE COMPONENTES
# ============================================================
# correlacion de rangos de las probabilidades y clientes compartidos en el top del corte final
# (solo conteos)
if (length(componentes) > 1) {
  ancho <- dcast(prob_componente, numero_de_cliente ~ componente, value.var = "prob")
  cat("Correlacion de Spearman entre componentes:\n")
  print(round(cor(ancho[, ..componentes], method = "spearman"), 4))

  top_ens <- tb_ensamble[pos <= corte_final, numero_de_cliente]
  top_cmp <- lapply(componentes, function(cmp)
    prob_componente[componente == cmp][order(-prob, numero_de_cliente)][1:corte_final, numero_de_cliente])
  names(top_cmp) <- componentes
  for (par in combn(componentes, 2, simplify = FALSE)) {
    en_comun <- length(intersect(top_cmp[[par[1]]], top_cmp[[par[2]]]))
    cat("Top", corte_final, "| en comun entre", par[1], "y", par[2], ":", en_comun,
        "(", round(100 * en_comun / corte_final, 1), "% )\n")
  }
  for (cmp in componentes) {
    n_ens <- length(intersect(top_cmp[[cmp]], top_ens))
    cat("Top", corte_final, "| en comun entre", cmp, "y el ensamble:", n_ens,
        "(", round(100 * n_ens / corte_final, 1), "% )\n")
  }
}

# ============================================================
# ARCHIVOS DE ENTREGA
# ============================================================
# probabilidades del ensamble ordenadas, para reproducir y auditar la entrega
fwrite(tb_ensamble[, list(pos, numero_de_cliente, prob)],
       file.path(dir_entrega, paste0("probabilidades_", etiqueta, "_", mes_future, ".csv")))

# formato pedido por la catedra: solo numero_de_cliente de 202108, sin encabezado, ids enteros
escribir_entrega <- function(corte, archivo) {
  stopifnot(corte <= nrow(tb_ensamble))
  fwrite(tb_ensamble[pos <= corte, list(numero_de_cliente)], archivo, col.names = FALSE)
  lineas <- readLines(archivo)
  stopifnot(length(lineas) == corte, !any(grepl("[^0-9]", lineas)))   # sin encabezado ni notacion cientifica
}

archivo_final <- file.path(dir_entrega, "monzon.csv")
escribir_entrega(corte_final, archivo_final)
cat("Entrega:", archivo_final, "| filas:", length(readLines(archivo_final)), "\n")
cat("md5 de la entrega:", unname(tools::md5sum(archivo_final)), "\n")

# ============================================================
# CIERRE DEL LOG
# ============================================================
cat("Fin:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "\n")
sink()

# ============================================================
# DISTRIBUCION MENSUAL DE LAS VARIABLES DE MENOS3
# ============================================================
# Agregados por foto_mes (201901-202108) de internet, tmobile_app y cmobile_app_trx, para ver si su
# distribucion cambia desde 202106 y si el cambio sigue en 202107-202108 (meses de produccion).
# Solo se imprimen agregados; no se muestran filas ni identificadores.

rm(list = ls())

# ============================================================
# CARGA DE LIBRERIAS
# ============================================================
library(data.table)

# ============================================================
# PARAMETROS
# ============================================================
archivo_datos <- "Segunda competencia/github/datasets/competencia_02_crudo.csv"
variables     <- c("internet", "tmobile_app", "cmobile_app_trx")

# ============================================================
# LOG DE LA CORRIDA
# ============================================================
dir_logs <- "Segunda competencia/competencia02/analisis/logs"
dir.create(dir_logs, showWarnings = FALSE, recursive = TRUE)
sink(file.path(dir_logs, "drift_menos3.txt"), split = TRUE)
cat("Corrida:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "| variables:", paste(variables, collapse = ", "), "\n")

# ============================================================
# LECTURA Y AGREGADOS POR MES
# ============================================================
datos <- fread(archivo_datos, select = c("foto_mes", variables))

agregar <- function(v) {
  datos[, list(variable  = v,
               n         = .N,
               pct_na    = round(100 * mean(is.na(get(v))), 2),
               pct_cero  = round(100 * mean(get(v) == 0, na.rm = TRUE), 2),
               media     = round(mean(get(v), na.rm = TRUE), 3),
               p90       = as.numeric(quantile(get(v), 0.90, na.rm = TRUE))),
        by = foto_mes]
}
tabla <- rbindlist(lapply(variables, agregar))
setorder(tabla, variable, foto_mes)

for (v in variables) {
  cat("\n====", v, "====\n")
  print(tabla[variable == v & foto_mes >= 202007, !"variable"])
}
fwrite(tabla, file.path(dir_logs, "drift_menos3.csv"))

# ============================================================
# CIERRE DEL LOG
# ============================================================
cat("\nFin:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "\n")
sink()
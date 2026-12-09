#!/bin/bash
# Lanza un script del stepwise (bf-nuevo.R o wf-rare.R) para un yaml y una lista de semillas primigenias, una atras de otra.
# Uso (desde la carpeta competencia02; el yaml tiene que estar en la carpeta del script):
# nohup bash lanzar_comp02.sh <script> <yaml> <primigenia1> [<primigenia2> ...] > lanzar_comp02.log 2>&1 &
# - saltea las primigenias que ya tienen resumen.csv (permite retomar si la VM se apago)
# - mide tiempo y pico de RAM de cada corrida (/usr/bin/time -v, al final de cada log)
# - sube la carpeta de resultados y el log al bucket
# - avisa por ntfy el resultado de cada corrida
# - al final apaga la VM solo si al menos una corrida termino bien y todo se subio al bucket

BUCKET="gs://veroestadisticamonzonvero123/comp02/exp"
NOTIFY="https://ntfy.sh/dmeyf15b-escopetamonzon"   # mismo canal que config-bf.yaml y config-rare.yaml

cd "$(dirname "$0")"
EXP_DIR="../exp_comp02"
SCRIPT="$1"
YAML="$2"
shift 2
if [ ! -f "$SCRIPT" ] || [ ! -f "$YAML" ] || [ $# -eq 0 ]; then
  echo "Uso: bash lanzar_comp02.sh <script> <yaml> <primigenia1> [<primigenia2> ...]"
  exit 1
fi
SCRIPT_DIR="$(dirname "$SCRIPT")"
PREFIJO=$(awk -F'"' '/exp_name:/ {print $2}' "$YAML")   #  p. ej. comp02bf_p00_base
if [ -z "$PREFIJO" ]; then
  echo "No encuentro exp_name en $YAML"
  exit 1
fi

ok=0
fallas=0
sin_subir=0

for PRIM in "$@"; do
  NOMBRE="${PREFIJO}_${PRIM}"

  if [ -f "$EXP_DIR/$NOMBRE/resumen.csv" ]; then
    echo "$(date): $NOMBRE ya estaba terminado, lo salteo"
    continue
  fi

  echo "$(date): arranca $NOMBRE"
  ( cd "$SCRIPT_DIR" && /usr/bin/time -v Rscript "$(basename "$SCRIPT")" "$(basename "$YAML")" "$PRIM" ) > "log_$NOMBRE.txt" 2>&1
  estado=$?

  if [ $estado -eq 0 ] && [ -f "$EXP_DIR/$NOMBRE/resumen.csv" ]; then
    ok=$((ok + 1))
    resultado="OK"
  else
    fallas=$((fallas + 1))
    resultado="FALLO (exit $estado)"
  fi
  echo "$(date): $NOMBRE $resultado"

  cp "log_$NOMBRE.txt" "$EXP_DIR/$NOMBRE/" 2>/dev/null
  rm -f "$EXP_DIR/$NOMBRE/modelito.txt"   # modelo temporal de la BO: no hace falta subirlo
  gcloud storage cp -r "$EXP_DIR/$NOMBRE" "$BUCKET/" || { echo "$(date): OJO, no se pudo subir $NOMBRE al bucket"; sin_subir=$((sin_subir + 1)); }
  gcloud storage cp "log_$NOMBRE.txt" "$BUCKET/logs/" || true
  curl -s -d "$NOMBRE: $resultado" "$NOTIFY" > /dev/null || true
done

echo "$(date): fin. OK: $ok | con error: $fallas"
curl -s -d "$PREFIJO terminado. OK: $ok | con error: $fallas" "$NOTIFY" > /dev/null || true

APAGAR="${APAGAR:-si}"   # APAGAR=no deja la VM prendida al terminar (para encadenar folds)
if [ "$APAGAR" = "si" ] && [ $ok -gt 0 ] && [ $sin_subir -eq 0 ]; then
  echo "$(date): al menos una corrida OK, apago la VM"
  sudo shutdown -h now
else
  echo "$(date): NO apago la VM (APAGAR=$APAGAR, OK: $ok, sin subir: $sin_subir)"
fi


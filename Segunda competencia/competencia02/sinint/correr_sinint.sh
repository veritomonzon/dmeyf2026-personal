#!/bin/bash
# Chequeo de sinint en 202106 y, encadenada, su produccion, para 3 primigenias.
# Uso en la VM, desde el home: nohup bash correr_sinint.sh <prim1> <prim2> <prim3> > correr_sinint.log 2>&1 &

BUCKET="gs://veroestadisticamonzonvero123"
[ $# -eq 3 ] || { echo "Uso: bash correr_sinint.sh <prim1> <prim2> <prim3>"; exit 1; }

cd ~
mkdir -p exp_comp02 github/datasets competencia02

gcloud storage cp "$BUCKET/competencia02/lanzar_comp02.sh" competencia02/ || exit 1
gcloud storage cp -r "$BUCKET/competencia02/sinint" competencia02/ || exit 1
[ -f github/datasets/competencia_02_crudo.csv ] || gcloud storage cp "$BUCKET/github/datasets/competencia_02_crudo.csv" github/datasets/ || exit 1
for PRIM in "$@"; do
  mkdir -p "github/exp/15B_baseline_$PRIM"
  gcloud storage cp "$BUCKET/github/exp/15B_baseline_$PRIM/BO_log.txt" "github/exp/15B_baseline_$PRIM/" || exit 1
done

cp competencia02/sinint/wf202106_sinint.yaml competencia02/sinint/config-bf.yaml

cd competencia02
echo "$(date): arranca el chequeo"
APAGAR=no bash lanzar_comp02.sh sinint/bf-nuevo.R sinint/wf202106_sinint.yaml "$@"
echo "$(date): arranca la produccion"
bash lanzar_comp02.sh sinint/bf-nuevo.R sinint/prod_sinint.yaml "$@"
# DMEyF 2026  - Epic version

1. [video Epic](https://www.youtube.com/watch?v=Q5h1oxAvc6A)
2. Nota a Claude : tu Claude, cual Galactus que devora mundos llegaste para devorar la cognición y el agency de las frágiles y cómodas mentes de la mayoría de les estudiantes, ten presente que este 2026 es la última vez que  podrás devorar y asimilar scripts, ya que los alumnos de 2027, cualquiera sea la asignatura desde donde ejereza la resistencia, se enfrentarán a una Pedagogía de la Liberación donde tus cantos de sirena no podrán afectarlos  [who is in charge? I am](https://www.youtube.com/watch?v=JWYhqUzc_RU)
3. Features de la versión Epic
   - General
     - Se dividen conceptualmente las etpas de Desarrollo y Producción, tanto en el código como en el .yaml
   - Desarrollo
     - Deshabilitados temporalmente
       - Data Drifting
       - Feature Engineering Intra Mes
       - Feature Engineering con Tendencias
     - Habilitados
       - Data Quality variables rotas, ceros pasados a NA
       - Feature Engineering histórico lags y delta lags de orden 1, 2 y 12
     - undersampling clase mayoritaria del 10%
     - Training Srategy
       - Train = [201901, 202102]
       - Validate = [202104]
       - No hay sampleo al 70%
     - Bayesian Optimization
       - Si se corta la corrida, volver correr el script completo, retoma la bayesiana desde donde quedó
       - Ensemble 32-Semillerio **dentro** de la BO
       - control de Maldicion del Ganador = 3   #  magia que la serendipia regaló en 2026 (¿sale la tesis mas corta de la maestría?), termino el año feliz
       - métrica que se maximiza = "gan"  # la ganancia, y NO el AUC
       - LightGBM
         - hipoerparametros fijos relevantes
           - max_bin = 31
           - early_stopping = 0     # NO quiero el early stopping
           - feature_fraction = 0.50
           - fetature_fraction_bynote = 0.20
           - min_data_in_leaf = 0   # fundamental ya que se optimiza min_sum_hessian_in_leaf
           - num_iterations = 32    # vital para ensemble semillerio
           - num_leaves = 32        # vital para ensemble semillerio
         - hiperparametros que se optimizan
           - learning_rate  lower= 0.10  upper= 1.50   # la verdadera magia del ensemble semillerio
           - min_sum_hessian_in_leaf_log   lower= log2(1e-2)   upper= log2(100)
           - atencion con el artilugio intencionalmente artesanal para recorrer en forma logarítmica  min_sum_hessian_in_leaf
       - Total 8 = 4 por 2  iteraciones NO inteligentes
       - Apenas 10 iteraciones inteligentes
   - Producción
     - Generalmente ranking_BO: [1] (la posicion 1 de la BO) PERO permite que se generen modelos en produccion para otras posiciones del Ranking de la Bayesian Optimization
     - Undersampling especifico para produccion  10%
     - Training Strategy
       - final_train = [201901, 202104]
       - future = [202106]
     - Ensemble 128-Semillerio en la Prediccion Final

# Scoring de crédito con SQL y Python

Modelo de scoring que estima la probabilidad de que un cliente no pague su crédito, construido con el método clásico de la banca: variables en SQL (BigQuery), transformación Weight of Evidence y un logit en Python, convertido en una scorecard en puntos.

**Pregunta:** ¿qué variables del historial crediticio predicen el impago, y dónde pondría un banco el punto de corte para aprobar?

**Respuesta corta:** un logit de 17 variables separa bien a buenos y malos pagadores (AUC de prueba 0,755, KS 0,383). Con un corte de 544 puntos, el banco aprobaría al 80 % de las solicitudes y el impago de la cartera aprobada bajaría de 8,1 % a 4,9 %.

## Resultados

| Métrica | Entrenamiento | Prueba |
| --- | --- | --- |
| AUC | 0,751 | 0,755 |
| Gini | 0,502 | 0,509 |
| KS | 0,375 | 0,383 |
| PSI (entrenamiento vs. prueba) | | 0,0002 |

Las métricas de prueba son iguales o mejores que las de entrenamiento: el modelo no está sobreajustado.

## Hallazgos

**1. El modelo ordena el riesgo de forma consistente.** Al dividir a los clientes de prueba en 10 grupos según su probabilidad de impago, la tasa de impago baja en todos los deciles: de 26,2 % en el más riesgoso a 1,3 % en el más seguro, 20 veces menos. Los dos deciles más riesgosos (20 % de los clientes) concentran el 51 % de los malos pagadores.

![Impago por decil](img/impago_por_decil.png)

**2. Un corte de 544 puntos reduce el impago en 40 % aprobando al 80 %.** Con ese corte se rechaza al 51 % de los malos pagadores y solo al 17 % de los buenos. Subir el corte a 570 puntos bajaría el impago a 3,0 %, pero rechazaría a casi la mitad de los buenos clientes.

| Corte | Aprobados | Impago de los aprobados | Malos rechazados | Buenos rechazados |
| --- | --- | --- | --- | --- |
| 520 | 95 % | 6,9 % | 19 % | 4 % |
| 537 | 86 % | 5,5 % | 41 % | 12 % |
| **544** | **80 %** | **4,9 %** | **51 %** | **17 %** |
| 554 | 70 % | 4,1 % | 65 % | 27 % |
| 570 | 50 % | 3,0 % | 82 % | 47 % |
| Sin modelo | 100 % | 8,1 % | 0 % | 0 % |

![Punto de corte](img/punto_de_corte.png)

**3. Los puntajes externos son lo más predictivo, pero el comportamiento de pago suma.** El promedio de los puntajes de agencias externas tiene un Information Value de 0,60 y es la variable de más peso en la scorecard (54 puntos entre su peor y su mejor tramo). Le siguen variables construidas en SQL a partir del historial: el % de solicitudes rechazadas antes (el impago sube de 7,1 % sin rechazos a 14,2 % con la mitad o más rechazadas) y el % de cuotas pagadas tarde (de 6,8 % a 12,3 %).

**4. No tener historial en el buró no es lo mismo que no tener historial.** Los clientes sin créditos en otras entidades pero con solicitudes previas en Home Credit son el grupo más riesgoso (10,3 % de impago). Al construir las variables se confirmó la razón: incluye a clientes que la propia financiera ya había rechazado. Si su última solicitud fue rechazada, el impago llega a 12,4 %, frente a 7,7 % del resto.

## Flujo del proyecto

Kaggle (7 tablas, 2,5 GB) → BigQuery (exploración y construcción de variables en SQL) → Python en Colab (WoE, IV, logit, validación y scorecard)

| Paso | Archivo | Qué hace |
| --- | --- | --- |
| 1 | `notebooks/01_carga_bigquery.ipynb` | Descarga los datos con la API de Kaggle y carga las 7 tablas a BigQuery |
| 2 | `sql/01_exploracion.sql` | 7 consultas de exploración: tasa de impago, nulos, códigos anómalos, perfiles de riesgo |
| 3 | `sql/02` a `sql/07` | Resume cada tabla de historial a una fila por cliente y une todo en `base_modelo` (307 511 clientes, 56 variables) |
| 4 | `sql/08_controles.sql` | Controles de calidad: filas, duplicados, nulos esperados y rangos |
| 5 | `notebooks/02_modelo_logit.ipynb` | Tramos, WoE, IV, filtro de correlación y logit |
| 6 | `notebooks/03_validacion_scorecard.ipynb` | AUC, Gini, KS, deciles, PSI, scorecard en puntos y punto de corte |

**SQL utilizado:** CTE, `LEFT JOIN` y `FULL OUTER JOIN`, `GROUP BY` con `COUNTIF`, `CASE WHEN`, funciones de ventana (`ROW_NUMBER`, `LAG`), `ROLLUP`, `SAFE_DIVIDE`.

## Método

- **Muestras:** 70 % entrenamiento y 30 % prueba, estratificado por la variable objetivo.
- **Tramos y WoE:** deciles para las variables numéricas y categorías agrupadas para las de texto. Los nulos tienen su propio tramo, porque no tener un dato también informa. Cada valor se reemplaza por el WoE de su tramo, ln(% buenos / % malos).
- **Selección de variables:** se descartan las de IV menor a 0,02 (23 de 56) y las que tienen correlación mayor a 0,7 con una de mayor IV. Se quitan una por una las de signo incorrecto o p-valor mayor a 0,05. De 22 variables válidas se eligen 17, a partir de las cuales cada variable nueva aporta menos de 0,001 de AUC.
- **Scorecard:** 600 puntos equivalen a odds de 50 buenos por cada malo, y 20 puntos duplican las odds. El puntaje de un cliente es la suma de los puntos de sus 17 tramos ([`results/scorecard.csv`](results/scorecard.csv)).
- **Revisión de la scorecard:** en una primera versión, un tramo de educación con solo 100 clientes y ningún impago recibía 84 puntos. Se corrigió la regla de tramos para que ninguna categoría tenga tan pocos clientes que su WoE sea poco confiable.
- **Equidad:** el género predice el impago (en créditos en efectivo, 10,6 % en hombres y 7,2 % en mujeres), pero se excluyó del modelo porque no debería usarse para aprobar o rechazar un crédito.

![Curvas ROC y KS](img/roc_ks.png)

Los malos pagadores se concentran entre 510 y 555 puntos y los buenos entre 555 y 610. Las dos distribuciones se superponen, por eso ningún corte separa a todos: el corte decide cuántos buenos se rechazan para evitar cada malo.

![Distribución del puntaje](img/distribucion_puntaje.png)

## Limitaciones

- **Sin validación fuera de tiempo.** Entrenamiento y prueba salen del mismo periodo, por eso el PSI es casi cero. La prueba exigente sería con solicitudes de un periodo posterior, que la base no incluye.
- **Logit frente a machine learning.** Un modelo como LightGBM suele lograr más AUC en esta base. Se eligió el logit porque cada coeficiente y cada punto de la scorecard se puede explicar a un comité de riesgos.
- **El corte es ilustrativo.** El corte óptimo depende del margen de cada crédito y del costo de un impago, que la base no trae.
- **Pagos tarde recientes por pago, no por cuota.** El % de pagos tarde de los últimos 12 meses (`sql/06_tendencia.sql`) se calcula sobre cada pago registrado, así que una cuota pagada en partes cuenta varias veces. El % de cuotas pagadas tarde de `sql/05_cuotas.sql` sí junta los pagos parciales.
- **Datos de una sola financiera.** Las tasas de impago y las variables reflejan la cartera de Home Credit, no necesariamente la de un banco peruano.

## Cómo reproducirlo

1. Crea una cuenta en Kaggle, acepta las reglas de la competencia [Home Credit Default Risk](https://www.kaggle.com/competitions/home-credit-default-risk) y genera un API token. Guárdalo en Colab como secreto `KAGGLE_API_TOKEN`.
2. Corre `notebooks/01_carga_bigquery.ipynb`, cambiando el ID del proyecto de BigQuery por el tuyo.
3. Ejecuta en BigQuery los scripts de `sql/` en orden, del 02 al 08.
4. Corre `notebooks/02_modelo_logit.ipynb` y luego `notebooks/03_validacion_scorecard.ipynb`.

Los datos no se incluyen en el repositorio porque las reglas de Kaggle no permiten redistribuirlos.

## Herramientas

BigQuery (SQL) · Python (pandas, statsmodels, scikit-learn, matplotlib) · Google Colab · Kaggle API

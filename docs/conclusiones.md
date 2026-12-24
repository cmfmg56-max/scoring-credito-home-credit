# Conclusiones: scoring de crédito con SQL y Python

Detalle de los hallazgos de cada fase del proyecto. El resumen está en el [README](../README.md).

## 1. Exploración de los datos (SQL)

Consultas en [`sql/01_exploracion.sql`](../sql/01_exploracion.sql), sobre `application_train` (307 511 solicitudes).

- **Base desbalanceada.** 24 825 impagos (8,07 %). Por eso el modelo se evalúa con AUC, Gini y KS, no con el porcentaje de aciertos: un modelo que aprobara a todos acertaría el 92 %.
- **La edad baja el riesgo de forma ordenada.** Impago de 11,5 % en menores de 30 años, 9,6 % entre 30 y 39, 7,7 % entre 40 y 49, 6,1 % entre 50 y 59 y 4,9 % en 60 o más.
- **Los créditos en efectivo son más riesgosos que los revolventes** en todos los tipos de ingreso. Los extremos son el asalariado con crédito en efectivo (9,9 %) y el empleado público con revolvente (3,3 %). Pensionistas y empleados públicos pagan mejor.
- **Los nulos informan.** `EXT_SOURCE_1` falta en el 56 % de los clientes y `EXT_SOURCE_3` en el 20 %. En vez de borrarlos o rellenarlos con promedios, los nulos tienen su propio tramo en el modelo.
- **Un código escondido.** `DAYS_EMPLOYED = 365243` (unos 1 000 años) aparece en 55 374 clientes (18 %): es un código de "sin empleo". Su impago es 5,4 % frente a 8,7 % del resto. Se convirtió en nulo y se creó la variable `sin_empleo`.
- **El grupo más riesgoso es el que no tiene buró pero sí solicitudes previas** (41 550 clientes, 10,3 %). Los que tienen ambos historiales incumplen 7,8 %, los que solo tienen buró 5,7 % y los que no tienen ninguno 7,3 %.
- **Género.** En créditos en efectivo, los hombres incumplen 10,6 % y las mujeres 7,2 %; en revolventes la diferencia casi desaparece (5,8 % y 5,3 %). Se decidió no usar el género en el score.

## 2. Construcción de variables (SQL)

Scripts [`sql/02`](../sql/02_app_limpia.sql) a [`sql/08`](../sql/08_controles.sql). Cada tabla de historial se resumió a una fila por cliente y todo se unió en `base_modelo` (307 511 clientes, 56 variables candidatas).

- **Capacidad de pago.** La cuota se lleva en promedio el 18 % del ingreso. Aun así, la relación cuota/ingreso casi no predice el impago (IV 0,005).
- **Buró.** No tener historial en el buró (10,1 % de impago) es peor que tenerlo con algún atraso mayor a 30 días (9,6 %). Los clientes con buró limpio incumplen 7,7 %.
- **Rechazos previos.** El impago sube con el % de solicitudes que Home Credit rechazó antes: 7,1 % sin rechazos, 7,8 % con menos de un cuarto rechazadas, 10,5 % con entre un cuarto y la mitad, y 14,2 % con la mitad o más. Esto explica el hallazgo de la exploración: el grupo sin buró pero con previas incluye a clientes que la propia financiera ya había rechazado.
- **Pagos tarde.** De 6,8 % en clientes que nunca pagaron tarde a 12,3 % en los que pagaron tarde al menos una de cada cuatro cuotas.
- **Lo reciente pesa.** Si la última solicitud del cliente fue rechazada, su impago es 12,4 %, frente a 7,7 % del resto (funciones de ventana `ROW_NUMBER` y `LAG`).
- **Controles.** `base_modelo` tiene exactamente una fila por cliente, la misma tasa de impago que la base original y ningún caso de años de empleo mayores que la edad.

## 3. Modelo logit

Notebook [`02_modelo_logit.ipynb`](../notebooks/02_modelo_logit.ipynb). Entrenamiento 215 257 clientes y prueba 92 254, ambas con 8,07 % de impago.

- **Poder predictivo (IV).** Lideran los puntajes externos: su promedio (0,60), `EXT_SOURCE_3` (0,32) y `EXT_SOURCE_2` (0,31). Les siguen el plazo aproximado (0,14) y los años de empleo (0,11). 23 de las 56 variables tienen IV menor a 0,02 y se descartan.
- **Selección.** 33 candidatas → 28 tras quitar correlaciones mayores a 0,7 → 22 con signo correcto y p-valor menor a 0,05 → 17 finales, a partir de las cuales cada variable nueva aporta menos de 0,001 de AUC.
- **La edad quedó fuera** pese a su IV de 0,08 y su WoE monótono: está muy correlacionada con los años de empleo y los puntajes externos, que ya recogen su información.
- **Modelo final.** 17 variables, todos los coeficientes con el signo esperado y significativos. AUC de 0,751 en entrenamiento y 0,755 en prueba.

Variables finales, de mayor a menor IV: promedio de puntajes externos, `EXT_SOURCE_3`, `EXT_SOURCE_1`, plazo aproximado, años de empleo, años de historial en buró, crédito sobre valor del bien, ocupación, % de solicitudes rechazadas, uso del crédito en buró, % de cuotas pagadas tarde, días entre solicitudes, tipo de ingreso, % de pagos tarde en los últimos 12 meses, créditos activos en buró, cambio en el % de pagos tarde y educación.

## 4. Validación y scorecard

Notebook [`03_validacion_scorecard.ipynb`](../notebooks/03_validacion_scorecard.ipynb).

- **Discriminación.** Gini de 0,509 y KS de 0,383 en prueba, dentro del rango considerado bueno para scoring de consumo.
- **Orden y calibración.** La tasa de impago baja en los 10 deciles, de 26,2 % a 1,3 %, y la probabilidad estimada coincide con el impago observado en cada decil.
- **Estabilidad.** PSI de 0,0002 entre entrenamiento y prueba.
- **Scorecard.** Los puntajes van de 467 a 644. El puntaje externo promedio pesa 54 puntos entre su peor y su mejor tramo; el plazo y el crédito sobre el valor del bien, 16 cada uno; ninguna otra variable más de 14.
- **Una corrección en el camino.** En la primera versión, la educación tenía el mayor rango de puntos (54) por un tramo de solo 100 clientes sin ningún impago, que recibía 84 puntos. Era un efecto de muestra pequeña, no un patrón. Se cambió la regla de tramos para que las categorías muy pequeñas se sumen a la más común; el rango de la educación bajó a 12 puntos y el modelo pasó de 16 a 17 variables.
- **Punto de corte.** 544 puntos aprueba al 80 % y deja un impago de 4,9 % en la cartera aprobada. Es un punto de partida: el corte final depende del margen de cada crédito y del apetito de riesgo de la entidad.

## Qué haría con más tiempo

- Validar fuera de tiempo, con solicitudes de un periodo posterior.
- Entrenar un LightGBM como referencia, para medir cuánto poder se sacrifica por usar un modelo explicable.
- Elegir el corte con una función de ganancia (margen de los créditos buenos frente a la pérdida de los impagos) en vez de una tasa de aprobación.

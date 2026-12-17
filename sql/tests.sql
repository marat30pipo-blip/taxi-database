-- 1. Разрешённый переход «Назначен → В пути» и запись в историю.
BEGIN;

SELECT taxi.assign_trip(221, 1, 1);

UPDATE taxi.trips
SET status_id = 3
WHERE trip_id = 221
RETURNING trip_id, status_id;

-- Ожидаем две строки: 1 → 2 и 2 → 3.
SELECT trip_id, old_status_id, new_status_id, changed_at
FROM taxi.trip_status_history
WHERE trip_id = 221
ORDER BY history_id;

-- 2. Повторно записываем тот же статус.
UPDATE taxi.trips
SET status_id = 3
WHERE trip_id = 221;

-- Ожидаем те же две строки.
SELECT trip_id, old_status_id, new_status_id, changed_at
FROM taxi.trip_status_history
WHERE trip_id = 221
ORDER BY history_id;

-- Проверяем штатное завершение: статус 4, 8 км и стоимость 350.00.
SELECT taxi.finish_trip(221, 1, 8);

SELECT trip_id, status_id, distance_km, final_amount
FROM taxi.trips
WHERE trip_id = 221;

ROLLBACK;


-- 3. Оплата завершённой поездки на правильную сумму.
BEGIN;

INSERT INTO taxi.payments (trip_id, amount)
SELECT trip_id, final_amount
FROM taxi.trips
WHERE trip_id = 211
RETURNING trip_id, amount, paid_at;

-- Ожидаем одну строку. Сумма платежа равна стоимости поездки.
SELECT t.trip_id, t.final_amount, p.amount
FROM taxi.trips AS t
JOIN taxi.payments AS p ON p.trip_id = t.trip_id
WHERE t.trip_id = 211;

ROLLBACK;


-- 4. Отрицательный тест. Запусти команду отдельно.
-- Ожидаем: «Переход из статуса 1 в статус 4 запрещён».
-- UPDATE taxi.trips
-- SET status_id = 4
-- WHERE trip_id = 221;

-- После ошибки статус заказа должен остаться «Новый», а история — пустой.
-- SELECT trip_id, status_id FROM taxi.trips WHERE trip_id = 221;
-- SELECT * FROM taxi.trip_status_history WHERE trip_id = 221;


-- 5. Отрицательный тест. Попытка оплатить новый заказ.
-- Ожидаем: «Оплата возможна только для завершённой поездки».
-- INSERT INTO taxi.payments (trip_id, amount)
-- VALUES (221, 350.00);

-- Проверяем, что платёж не появился.
-- SELECT * FROM taxi.payments WHERE trip_id = 221;


-- 6. Отрицательный тест. Попытка оплатить завершённый заказ
-- на сумму на один рубль больше итоговой стоимости.
-- Ожидаем: «Сумма оплаты ... не совпадает со стоимостью заказа».
-- INSERT INTO taxi.payments (trip_id, amount)
-- SELECT trip_id, final_amount + 1
-- FROM taxi.trips
-- WHERE trip_id = 211;

-- Проверяем, что платёж не появился.
-- SELECT * FROM taxi.payments WHERE trip_id = 211;

-- 7. Назначение без указания водителя и машины.
-- Ожидаем нарушение ограничения trips_assignment_required_check.
-- UPDATE taxi.trips
-- SET status_id = 2
-- WHERE trip_id = 221;


-- 8. Завершение поездки без указания расстояния и стоимости.
-- Заказ №241 на чистых демоданных имеет статус «В пути».
-- Ожидаем нарушение ограничения trips_completion_data_check.
-- UPDATE taxi.trips
-- SET status_id = 4
-- WHERE trip_id = 241;


-- 9. Попытка изменить стоимость уже оплаченного заказа.
-- Ожидаем: «Расстояние и стоимость завершённого заказа №101 менять нельзя».
-- UPDATE taxi.trips
-- SET final_amount = final_amount + 1
-- WHERE trip_id = 101;

-- После ошибки обе суммы по-прежнему совпадают.
-- SELECT t.trip_id, t.final_amount, p.amount
-- FROM taxi.trips AS t
-- JOIN taxi.payments AS p ON p.trip_id = t.trip_id
-- WHERE t.trip_id = 101;

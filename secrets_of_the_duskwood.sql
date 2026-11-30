/* Проект «Секреты Тёмнолесья»
 * Цель проекта: изучить влияние характеристик игроков и их игровых персонажей 
 * на покупку внутриигровой валюты «райские лепестки», а также оценить 
 * активность игроков при совершении внутриигровых покупок
 * 
 * Автор: Ананьев Е.В.
 * Дата: 09.05.2026
*/

-- Часть 1. Исследовательский анализ данных
-- Задача 1. Исследование доли платящих игроков

-- 1.1. Доля платящих пользователей по всем данным:
SELECT COUNT(id) AS total_users, SUM(payer) AS payer_users, ROUND(AVG(payer)*100,2) AS per_shaer
FROM fantasy.users;
-- 1.2. Доля платящих пользователей в разрезе расы персонажа:
SELECT race, SUM(payer) AS payer_users, COUNT(id) AS total_users, ROUND(AVG(payer)*100,2) AS per_shaer
FROM fantasy.users
LEFT JOIN fantasy.race USING (race_id)
GROUP BY race
ORDER BY per_shaer DESC;
-- Задача 2. Исследование внутриигровых покупок
-- 2.1. Статистические показатели по полю amount:
SELECT COUNT(transaction_id) AS total_tran, SUM(amount) AS total_amount, MIN(amount) AS min_amount, MAX(amount) AS max_amount, AVG(amount) AS avg_amount, 
PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY amount) AS perc, STDDEV(amount) AS stand_dev
FROM fantasy.events;
-- (Дополнительно) Статистические показатели по полю amount без нулевых покупок
SELECT COUNT(transaction_id) AS total_tran, SUM(amount) AS total_amount, MIN(amount) AS min_amount, MAX(amount) AS max_amount, AVG(amount) AS avg_amount, 
PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY amount) AS perc, STDDEV(amount) AS stand_dev
FROM fantasy.events
WHERE amount<>0;
-- 2.2: Аномальные нулевые покупки:
SELECT (SELECT COUNT(*) FROM fantasy.events WHERE amount = 0) AS null_tran,
(SELECT COUNT(*) FROM fantasy.events WHERE amount = 0) * 100.0 / COUNT(*) AS per
FROM fantasy.events;
-- 2.3: Популярные эпические предметы:
WITH orders_stat AS (
    SELECT
        COUNT(DISTINCT id) AS total_payers,
        COUNT(transaction_id) AS total_orders
    FROM fantasy.events
    WHERE amount > 0
)
-- Группируем данные по предметам и считаем все доли
SELECT
    i.game_items AS game_item,
    COUNT(e.transaction_id) AS total_orders,
    (COUNT(e.transaction_id)::real / (SELECT total_orders FROM orders_stat)*100)::numeric(6,4) AS order_share,
    (COUNT(DISTINCT e.id)::real / (SELECT total_payers FROM orders_stat)*100)::numeric(6,4) AS player_share
FROM fantasy.events AS e
LEFT JOIN fantasy.items AS i ON e.item_code = i.item_code
WHERE e.amount > 0
GROUP BY i.game_items
ORDER BY total_orders DESC;
-- Часть 2. Решение ad hoc-задачи
-- Задача: Зависимость активности игроков от расы персонажа:
WITH 
-- Общее число игроков по расам
race_players AS (
	SELECT r.race_id, r.race, COUNT(DISTINCT u.id) AS player_race
	FROM fantasy.users u
	LEFT JOIN fantasy.race r ON u.race_id = r.race_id
	GROUP BY r.race_id, r.race
),
-- Покупки: для каждого игрока считаем покупки (только с ненулевой суммой) и есть ли у него признак payer=1
user_purchases AS (
    SELECT 
        u.id,
        u.race_id,
        COUNT(e.transaction_id) AS purchases_per_user,
        SUM(e.amount) AS sum_per_user,
        MAX(CASE WHEN u.payer = 1 THEN 1 ELSE 0 END) AS is_real_payer
    FROM fantasy.users u
    LEFT JOIN fantasy.events e ON u.id = e.id
    WHERE e.amount <> 0
    GROUP BY u.id, u.race_id
),
-- Агрегация по расам: покупатели, доли, средние показатели
race_stats AS (
    SELECT 
        rp.race_id,
        rp.race,
        COUNT(DISTINCT up.id) AS buyers,  -- Игроки с хотя бы одной покупкой
        SUM(up.is_real_payer) AS real_payers, -- Сколько из них платили реальными деньгами
        AVG(up.purchases_per_user) AS avg_purch_per_player,
        AVG(up.sum_per_user) AS avg_sum_per_player
    FROM user_purchases up
    LEFT JOIN race_players rp ON up.race_id = rp.race_id
    GROUP BY rp.race_id, rp.race
)
-- Финальная сборка с процентами
SELECT 
    rs.race_id,
    rs.race,
    rp.player_race,
    rs.buyers,
    ROUND((rs.buyers * 100.0 / rp.player_race), 2) AS share_of_all_players, -- Доля игроков которые совершают внутриигровые покупки от всех игроков
    ROUND((rs.real_payers * 100.0 / rs.buyers), 2) AS share_pay, -- Доля платящих игроков среди игроков, которые совершили внутриигровые покупки
    rs.avg_purch_per_player, -- Среднее количество покупок на одного игрока
    (rs.avg_sum_per_player / rs.avg_purch_per_player) AS avg_amount_per_player, -- Средняя стоимость одной покупки на одного
    rs.avg_sum_per_player -- Средняя суммарная стоимость трат на одного
FROM race_stats rs
LEFT JOIN race_players rp ON rs.race_id = rp.race_id
ORDER BY race_id, race;
-- Исходный запрос
select
    c.client_id, c.name, c.age,
    (select count(*) from accounts a where a.client_id = c.client_id)
        as total_accounts,
    (select sum(a.balance) from accounts a where a.client_id = c.client_id)
        as total_balance,
    (
        select count(*)
        from transactions t
        join accounts a on t.account_id = a.account_id
        where a.client_id = c.client_id and t.transaction_type = 'deposit'
    ) as total_deposits,
    (
        select count(*)
        from transactions t
        join accounts a on t.account_id = a.account_id
        where a.client_id = c.client_id and t.transaction_type = 'withdrawal'
    ) as total_withdrawals
from clients c
where c.registration_date >= '2020-01-01'
order by total_balance desc;


-- Индексы 
-- 1. Фильтр WHERE registration_date >= '2020-01-01'
CREATE INDEX idx_clients_registration_date
    ON clients (registration_date);

-- 2. JOIN accounts → clients
CREATE INDEX idx_accounts_client_id
    ON accounts (client_id);

-- 3. JOIN transactions → accounts (внешний ключ)
CREATE INDEX idx_transactions_account_id
    ON transactions (account_id);

-- 4. Составной индекс для GROUP BY + FILTER по типу транзакции
CREATE INDEX idx_transactions_account_type
    ON transactions (account_id, transaction_type);


-- Оптимизированный запрос
WITH c0 AS (
  SELECT client_id, name, age
  FROM clients
  WHERE registration_date >= DATE '2020-01-01'
),
acc AS (
  SELECT
    client_id,
    COUNT(*)            AS total_accounts,
    SUM(balance)        AS total_balance
  FROM accounts
  GROUP BY client_id
),
trx AS (
  SELECT
    a.client_id,
    COUNT(*) FILTER (WHERE t.transaction_type = 'deposit')    AS total_deposits,
    COUNT(*) FILTER (WHERE t.transaction_type = 'withdrawal') AS total_withdrawals
  FROM accounts a
  LEFT JOIN transactions t
    ON t.account_id = a.account_id
  GROUP BY a.client_id
)
SELECT
  c.client_id,
  c.name,
  c.age,
  COALESCE(acc.total_accounts, 0)     AS total_accounts,
  COALESCE(acc.total_balance,  0.00)  AS total_balance,
  COALESCE(trx.total_deposits, 0)     AS total_deposits,
  COALESCE(trx.total_withdrawals, 0)  AS total_withdrawals
FROM c0 c
LEFT JOIN acc ON acc.client_id = c.client_id
LEFT JOIN trx ON trx.client_id = c.client_id
ORDER BY total_balance DESC;

-- Подзапросы заменены на предагрегации (GROUP BY) и LEFT JOIN, чтобы не выполнять одинаковые вычисления по одному клиенту за раз много раз.
-- Подсчеты депозитов/снятий объединены в один проход по транзакциям через условную агрегацию COUNT(*) FILTER (WHERE ...),
-- вместо двух отдельных подзапросов.
-- Добавлен COALESCE(...), чтобы клиенты без счетов/транзакций получали нули, а не NULL.
-- Сортировка оставлена по алиасу total_balance, что в postgres допустимо в ORDER BY.

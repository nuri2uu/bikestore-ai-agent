import pytest

from sql_guard import UnsafeQueryError, ensure_read_only


@pytest.mark.parametrize("query", [
    "SELECT TOP 10 * FROM vw_TopSellingProducts ORDER BY TotalRevenue DESC;",
    "WITH s AS (SELECT StoreID FROM Stores) SELECT * FROM s",
    "SELECT * FROM Products WHERE ProductName = 'Drop; update set'",
    "SELECT OrderDate AS [Update] FROM Orders -- delete nothing",
    "SELECT UpdatedAt, CreatedBy FROM Orders",
])
def test_reads_are_allowed(query):
    assert ensure_read_only(query)


@pytest.mark.parametrize("query", [
    "DROP TABLE Orders",
    "SELECT 1; DROP TABLE Orders",
    "SELECT 1 DROP TABLE Orders",
    "SELECT 1\nDELETE FROM Orders",
    "SELECT * INTO Copy FROM Orders",
    "WITH s AS (SELECT 1 AS x) DELETE FROM Orders",
    "SELECT 1 EXEC xp_cmdshell 'dir'",
    "SELECT * FROM OPENROWSET(BULK 'C:\\secret.txt', SINGLE_CLOB) AS f",
    "SELECT 1 AS [a]]'] DROP TABLE Orders --'",
    "SELECT 1 /* /* */ ' */ DROP TABLE Orders --'",
    "SELECT 1 -- x\r ' \n DROP TABLE Orders --'",
    "",
])
def test_writes_are_rejected(query):
    with pytest.raises(UnsafeQueryError):
        ensure_read_only(query)

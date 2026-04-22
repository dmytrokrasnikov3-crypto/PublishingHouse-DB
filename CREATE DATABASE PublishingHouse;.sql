CREATE DATABASE PublishingHouse;
GO

USE PublishingHouse;
GO


CREATE TABLE Country (
    ID_COUNTRY INT PRIMARY KEY,
    NameCountry NVARCHAR(100) NOT NULL
);

CREATE TABLE Themes (
    ID_THEME INT PRIMARY KEY,
    NameTheme NVARCHAR(100) NOT NULL
);

CREATE TABLE Authors (
    ID_AUTHOR INT PRIMARY KEY,
    FirstName NVARCHAR(50),
    LastName NVARCHAR(50),
    ID_COUNTRY INT FOREIGN KEY REFERENCES Country(ID_COUNTRY)
);

CREATE TABLE Shops (
    ID_SHOP INT PRIMARY KEY,
    NameShop NVARCHAR(100),
    ID_COUNTRY INT FOREIGN KEY REFERENCES Country(ID_COUNTRY)
);

CREATE TABLE Books (
    ID_BOOK INT PRIMARY KEY,
    NameBook NVARCHAR(255) NOT NULL,
    ID_THEME INT FOREIGN KEY REFERENCES Themes(ID_THEME),
    ID_AUTHOR INT FOREIGN KEY REFERENCES Authors(ID_AUTHOR),
    Price DECIMAL(10, 2),
    DrawingOfBook INT,
    DateOfPublish DATE,
    Pages INT
);

CREATE TABLE Sales (
    ID_SALE INT PRIMARY KEY,
    ID_BOOK INT FOREIGN KEY REFERENCES Books(ID_BOOK),
    DateOfSale DATE,
    Price DECIMAL(10, 2),
    Quantity INT,
    ID_SHOP INT FOREIGN KEY REFERENCES Shops(ID_SHOP)
);
GO


CREATE VIEW View_TopAuthors AS
SELECT 
    a.FirstName, 
    a.LastName, 
    SUM(s.Price * s.Quantity) AS TotalRevenue
FROM Authors a
JOIN Books b ON a.ID_AUTHOR = b.ID_AUTHOR
JOIN Sales s ON b.ID_BOOK = s.ID_BOOK
WHERE s.DateOfSale >= DATEADD(year, -1, GETDATE())
GROUP BY a.ID_AUTHOR, a.FirstName, a.LastName
HAVING SUM(s.Price * s.Quantity) > 50000;
GO

SELECT * FROM Authors;
SELECT * FROM View_TopAuthors;

CREATE TABLE ShopAuthors (
    FirstName NVARCHAR(50),
    LastName NVARCHAR(50),
    NameShop NVARCHAR(100),
    NameCountry NVARCHAR(100)
);
GO

INSERT INTO ShopAuthors (FirstName, LastName, NameShop, NameCountry)
SELECT 
    a.FirstName, 
    a.LastName, 
    sh.NameShop, 
    c.NameCountry
FROM Authors a
JOIN Books b ON a.ID_AUTHOR = b.ID_AUTHOR
JOIN Sales s ON b.ID_BOOK = s.ID_BOOK
JOIN Shops sh ON s.ID_SHOP = sh.ID_SHOP
JOIN Country c ON sh.ID_COUNTRY = c.ID_COUNTRY
WHERE a.ID_AUTHOR IN (
    SELECT b2.ID_AUTHOR
    FROM Books b2
    JOIN Sales s2 ON b2.ID_BOOK = s2.ID_BOOK
    GROUP BY b2.ID_AUTHOR
    HAVING COUNT(DISTINCT s2.ID_SHOP) > 1
);
GO

SELECT * FROM ShopAuthors;


GO
CREATE OR ALTER PROCEDURE GetBooksByCountryAndDate
    @CountryName NVARCHAR(100), 
    @InputDate DATE             
AS
BEGIN
    SET NOCOUNT ON;

    IF @InputDate > GETDATE()
    BEGIN
        DECLARE @DateString NVARCHAR(20) = CAST(@InputDate AS NVARCHAR(20));

        RAISERROR(N'Критична помилка: Ви ввели дату з майбутнього (%s).', 16, 1, @DateString);
        RETURN;
    END

    SELECT 
        b.NameBook AS [Назва книги],
        a.FirstName + N' ' + a.LastName AS [Автор],
        c.NameCountry AS [Країна проживання],
        b.DateOfPublish AS [Дата видання],
        b.Price AS [Ціна]
    FROM Books b
    JOIN Authors a ON b.ID_AUTHOR = a.ID_AUTHOR
    JOIN Country c ON a.ID_COUNTRY = c.ID_COUNTRY
    WHERE c.NameCountry = @CountryName
        AND b.DateOfPublish > @InputDate;
END;
GO

EXEC GetBooksByCountryAndDate 
    @CountryName = N'Україна', 
    @InputDate = '2010-01-01';

EXEC GetBooksByCountryAndDate 
    @CountryName = N'Україна', 
    @InputDate = '2027-01-01';

GO
CREATE OR ALTER FUNCTION GetAuthorSalesStats
(
    @FirstName NVARCHAR(50),
    @LastName NVARCHAR(50)
)
RETURNS TABLE
AS
RETURN
(
    SELECT 
        a.FirstName + N' ' + a.LastName AS FullName,
        ISNULL(SUM(s.Quantity), 0) AS TotalBooksSold
    FROM Authors a
    LEFT JOIN Books b ON a.ID_AUTHOR = b.ID_AUTHOR
    LEFT JOIN Sales s ON b.ID_BOOK = s.ID_BOOK
    WHERE a.FirstName = @FirstName AND a.LastName = @LastName
    GROUP BY a.ID_AUTHOR, a.FirstName, a.LastName
);
GO

SELECT * FROM dbo.GetAuthorSalesStats(N'Сергій', N'Жадан');

SELECT * FROM dbo.GetAuthorSalesStats(N'Джоан', N'Роулінг');

GO
CREATE OR ALTER PROCEDURE RegisterBookSale
    @BookID INT,    
    @ShopID INT, 
    @SalePrice DECIMAL(10, 2),
    @Quantity INT     
AS
BEGIN
    BEGIN TRANSACTION;

    BEGIN TRY
        DECLARE @CurrentStock INT;
        
        SELECT @CurrentStock = DrawingOfBook 
        FROM Books 
        WHERE ID_BOOK = @BookID;

        IF @CurrentStock IS NULL OR @CurrentStock < @Quantity
        BEGIN
            DECLARE @ErrorMsg NVARCHAR(255) = N'Помилка: недостатньо примірників на складі. Залишок: ' + CAST(ISNULL(@CurrentStock, 0) AS NVARCHAR(10));
            RAISERROR(@ErrorMsg, 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END

        DECLARE @NewSaleID INT;
        SELECT @NewSaleID = ISNULL(MAX(ID_SALE), 0) + 1 FROM Sales;

        INSERT INTO Sales (ID_SALE, ID_BOOK, DateOfSale, Price, Quantity, ID_SHOP)
        VALUES (@NewSaleID, @BookID, GETDATE(), @SalePrice, @Quantity, @ShopID);

        UPDATE Books
        SET DrawingOfBook = DrawingOfBook - @Quantity
        WHERE ID_BOOK = @BookID;

        COMMIT TRANSACTION;
        PRINT N'Продаж успішно зареєстровано!';
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END;
GO

EXEC RegisterBookSale @BookID = 1, @ShopID = 1, @SalePrice = 350.00, @Quantity = 5;

EXEC RegisterBookSale @BookID = 1, @ShopID = 1, @SalePrice = 350.00, @Quantity = 999999;

GO
CREATE TABLE BooksPriceHistory (
    ID_HISTORY INT IDENTITY(1,1) PRIMARY KEY,
    BookName NVARCHAR(255),
    ChangeDate DATETIME DEFAULT GETDATE(),
    OldPrice DECIMAL(10, 2),
    NewPrice DECIMAL(10, 2)
);
GO

GO
CREATE OR ALTER TRIGGER trg_BooksPriceHistory
ON Books
AFTER UPDATE
AS
BEGIN
    IF UPDATE(Price)
    BEGIN
        INSERT INTO BooksPriceHistory (BookName, OldPrice, NewPrice)
        SELECT 
            i.NameBook,
            d.Price,
            i.Price 
        FROM inserted i
        JOIN deleted d ON i.ID_BOOK = d.ID_BOOK
        WHERE i.Price <> d.Price;
    END
END;
GO

UPDATE Books 
SET Price = 450.00 
WHERE ID_BOOK = 1;

SELECT * FROM BooksPriceHistory;

SELECT 
    a.FirstName + N' ' + a.LastName AS [Автор],
    c.NameCountry AS [Країна],
    b.NameBook AS [Назва книги],
    b.Pages AS [Кількість сторінок],
    N'Найбільш об''ємна' AS [Тип звіту]
FROM Books b
JOIN Authors a ON b.ID_AUTHOR = a.ID_AUTHOR
JOIN Country c ON a.ID_COUNTRY = c.ID_COUNTRY
WHERE b.Pages = (SELECT MAX(Pages) FROM Books)

UNION ALL

SELECT 
    a.FirstName + N' ' + a.LastName AS [Автор],
    c.NameCountry AS [Країна],
    b.NameBook AS [Назва книги],
    b.Pages AS [Кількість сторінок],
    N'Найменш об''ємна' AS [Тип звіту]
FROM Books b
JOIN Authors a ON b.ID_AUTHOR = a.ID_AUTHOR
JOIN Country c ON a.ID_COUNTRY = c.ID_COUNTRY
WHERE b.Pages = (SELECT MIN(Pages) FROM Books)

ORDER BY [Кількість сторінок] DESC;
"""BikeStore AI Agent: questions in Russian -> T-SQL -> results from SQL Server."""

import json
import os
from contextlib import closing
from pathlib import Path
from typing import Optional

import google.generativeai as genai
import pyodbc
from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.responses import FileResponse, JSONResponse
from pydantic import BaseModel

from sql_guard import UnsafeQueryError, ensure_read_only

# Load environment variables
load_dotenv()

# ============================================================================
# FastAPI App Setup
# ============================================================================

app = FastAPI(title="BikeStore AI Agent", version="1.0")
INDEX_HTML = Path(__file__).parent / "static" / "index.html"


class Question(BaseModel):
    question: str


class SqlQuery(BaseModel):
    query: str

# ============================================================================
# Database Configuration
# ============================================================================

DB_SERVER = os.getenv("DB_SERVER", "localhost")
DB_NAME = os.getenv("DB_NAME", "BikeStore")
DB_DRIVER = os.getenv("DB_DRIVER", "{ODBC Driver 17 for SQL Server}")

def get_db_connection():
    """Create SQL Server connection using Windows Authentication"""
    try:
        conn_str = f"Driver={DB_DRIVER};Server={DB_SERVER};Database={DB_NAME};Trusted_Connection=yes;"
        conn = pyodbc.connect(conn_str)
        return conn
    except pyodbc.Error as e:
        print(f"Database connection error: {e}")
        raise

# ============================================================================
# Gemini AI Setup
# ============================================================================

api_key = os.getenv("GEMINI_API_KEY")
if not api_key:
    raise ValueError("GEMINI_API_KEY environment variable not set!")

genai.configure(api_key=api_key)
gemini_model = genai.GenerativeModel(os.getenv("GEMINI_MODEL", "gemini-3.6-flash"))

# ============================================================================
# Helper Functions
# ============================================================================

def execute_sql_query(query: str) -> list[dict]:
    """Check that the query is read-only, run it and return rows as dicts."""
    query = ensure_read_only(query)
    with closing(get_db_connection()) as conn:
        cursor = conn.cursor()
        cursor.execute(query)
        columns = [column[0] for column in cursor.description]
        rows = [dict(zip(columns, row)) for row in cursor.fetchall()]
    # dates and decimals are not JSON types, so turn them into strings
    return json.loads(json.dumps(rows, ensure_ascii=False, default=str))


def generate_sql_query(user_question: str) -> str:
    """Use Gemini to generate SQL query from natural language question"""
    
    # System prompt with database schema
    system_prompt = """You are a SQL Server expert. The user will ask questions about a bike retail database in RUSSIAN.

DATABASE SCHEMA:
- Brands (BrandID, BrandName)
- Categories (CategoryID, CategoryName)
- Products (ProductID, ProductName, BrandID, CategoryID, ModelYear, ListPrice)
- Stores (StoreID, StoreName, Phone, Email, Street, City, State, ZipCode)
- Customers (CustomerID, FirstName, LastName, Phone, Email, Street, City, State, ZipCode)
- Staff (StaffID, FirstName, LastName, Email, Phone, Active, StoreID, ManagerID)
- Orders (OrderID, CustomerID, OrderStatus, OrderDate, RequiredDate, ShippedDate, StoreID, StaffID)
- OrderItems (OrderID, ItemNumber, ProductID, Quantity, ListPrice, Discount)
- Stocks (StoreID, ProductID, Quantity)

AVAILABLE VIEWS (with exact column names):
- vw_StoreSalesSummary (StoreID, StoreName, City, State, TotalOrders, UniqueCustomers, TotalRevenue, AOV, LastOrderDate)
- vw_TopSellingProducts (ProductID, ProductName, BrandName, CategoryName, TotalQuantitySold, TotalRevenue, AvgSellingPrice)
- vw_InventoryStatus (StoreID, StoreName, City, ProductID, ProductName, CategoryName, CurrentStock, StockLevel, ListPrice)
- vw_StaffPerformance (StaffID, StaffName, Email, Phone, StoreName, TotalOrders, UniqueCustomers, TotalRevenue, AvgOrderValue, LastSaleDate)
- vw_RegionalTrends (State, City, StoreCount, TotalOrders, TotalRevenue, AvgOrderValue, RevenuePerStore)
- vw_SalesByCategory (CategoryID, CategoryName, ProductCount, TotalUnitsSold, TotalRevenue, TotalDiscounts, NetOfDiscountPercent, TotalOrders)
- vw_CustomerProfile (CustomerID, CustomerName, Email, Phone, City, State, TotalOrders, LifetimeValue, AvgOrderValue, FirstOrderDate, LastOrderDate, CustomerLifespanDays)

NOTE: there is no cost data, so profit and margin cannot be calculated.

IMPORTANT: Always use the EXACT column names listed above (e.g. TotalRevenue, not Revenue). Never invent column names.

RULES:
1. Only generate SELECT queries (read-only)
2. Always use TOP 100 for large result sets
3. Use views when available
4. Handle NULL values gracefully
5. Respond in RUSSIAN language
6. Include helpful commentary about the results

For the user's question, respond with:
1. Generated SQL query (wrapped in <sql></sql> tags)
2. Brief explanation in Russian

Example:
<sql>
SELECT TOP 10 * FROM vw_TopSellingProducts ORDER BY TotalRevenue DESC
</sql>

Объяснение: Этот запрос показывает топ-10 самых продаваемых товаров по выручке."""

    full_prompt = system_prompt + "\n\nВопрос пользователя: " + user_question

    response = gemini_model.generate_content(
        full_prompt,
        generation_config=genai.types.GenerationConfig(
            max_output_tokens=1000,
            temperature=0.2,
        )
    )

    return response.text

def extract_explanation(response: str) -> str:
    """The model writes its explanation after the SQL block."""
    if "</sql>" in response:
        return response.split("</sql>", 1)[1].strip()
    return ""


def extract_sql_from_response(response: str) -> Optional[str]:
    """Extract SQL query from Gemini's response"""
    if "<sql>" in response and "</sql>" in response:
        start = response.find("<sql>") + 5
        end = response.find("</sql>")
        return response[start:end].strip()
    
    # Fallback: Gemini sometimes uses markdown code blocks instead
    if "```sql" in response:
        start = response.find("```sql") + 6
        end = response.find("```", start)
        if end != -1:
            return response[start:end].strip()
    
    if "```" in response:
        start = response.find("```") + 3
        end = response.find("```", start)
        if end != -1:
            candidate = response[start:end].strip()
            if candidate.upper().startswith("SELECT"):
                return candidate
    
    # Last resort: look for a line starting with SELECT
    for line in response.split("\n"):
        if line.strip().upper().startswith("SELECT"):
            idx = response.find(line)
            rest = response[idx:]
            # cut off at first blank line or explanation marker
            end_markers = ["\n\n", "Объяснение"]
            end_pos = len(rest)
            for marker in end_markers:
                pos = rest.find(marker)
                if pos != -1:
                    end_pos = min(end_pos, pos)
            return rest[:end_pos].strip().rstrip(";") + ";"
    
    return None

# ============================================================================
# API Endpoints
# ============================================================================

@app.get("/")
def root():
    """Serve the web interface"""
    return FileResponse(INDEX_HTML)

@app.post("/api/ask")
def ask_question(body: Question):
    """Turn a question into SQL, run it and return the rows."""
    try:
        ai_response = generate_sql_query(body.question)
        sql_query = extract_sql_from_response(ai_response)
        if not sql_query:
            return JSONResponse({
                "status": "error",
                "message": "Could not generate SQL query",
                "ai_response": ai_response,
            })

        results = execute_sql_query(sql_query)
        return {
            "status": "success",
            "question": body.question,
            "sql_query": sql_query,
            "ai_explanation": extract_explanation(ai_response),
            "results": results,
            "row_count": len(results),
        }
    except UnsafeQueryError as e:
        return JSONResponse({"status": "error", "message": str(e)}, status_code=400)
    except Exception as e:
        return JSONResponse({"status": "error", "message": str(e)}, status_code=500)


@app.post("/api/execute-sql")
def execute_sql(body: SqlQuery):
    """Run a SELECT written by the user."""
    try:
        results = execute_sql_query(body.query)
        return {
            "status": "success",
            "query": body.query,
            "results": results,
            "row_count": len(results),
        }
    except UnsafeQueryError as e:
        return JSONResponse({"status": "error", "message": str(e)}, status_code=400)
    except Exception as e:
        return JSONResponse({"status": "error", "message": str(e)}, status_code=500)


@app.get("/api/health")
def health_check():
    """Health check endpoint"""
    try:
        with closing(get_db_connection()) as conn:
            count = conn.cursor().execute("SELECT COUNT(*) FROM Orders").fetchone()[0]
        return {"status": "ok", "database": DB_NAME, "orders_count": count}
    except Exception as e:
        return JSONResponse({"status": "error", "message": str(e)}, status_code=500)


# ============================================================================
# Run the Application
# ============================================================================

if __name__ == "__main__":
    import uvicorn
    
    print("🚀 BikeStore AI Agent Starting...")
    print(f"📍 Database: {DB_NAME} on {DB_SERVER}")
    print("\n🌐 Open your browser: http://localhost:8000")
    print("Press Ctrl+C to stop\n")
    
    uvicorn.run(app, host="127.0.0.1", port=8000)

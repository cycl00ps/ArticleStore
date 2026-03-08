# app/main.py
import uvicorn
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse
from pathlib import Path
from . import db, routes

# Create FastAPI application instance
app = FastAPI(
    title="News Article Store API",
    version="0.1.0",
    description="REST API for storing and retrieving news articles. Articles are identified by SHA-1 hash of URL + published date.",
    docs_url="/docs",
    redoc_url="/redoc",
    openapi_url="/openapi.json"
)

# CORS middleware (configure as needed for production)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Restrict in production to specific domains
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Register API routes
app.include_router(routes.router)

# Mount static files directory
static_dir = Path(__file__).parent.parent / "static"
if static_dir.exists():
    app.mount("/static", StaticFiles(directory=str(static_dir)), name="static")

# Health check endpoint
@app.get("/healthz", tags=["health"])
async def health():
    """
    Health check endpoint for monitoring and load balancers.
    Returns 200 OK if the service is running.
    """
    return {"status": "ok"}

# Root endpoint - serve web UI
@app.get("/", tags=["root"])
async def root():
    """
    Serve the web UI index page.
    """
    index_path = static_dir / "index.html"
    if index_path.exists():
        return FileResponse(str(index_path))
    # Fallback if index.html doesn't exist yet
    return {
        "name": "News Article Store API",
        "version": "0.1.0",
        "docs": "/docs",
        "health": "/healthz"
    }

# Create tables on startup (only for development/testing)
# In production, use Alembic migrations instead
@app.on_event("startup")
async def on_startup():
    """
    Initialize database tables on application startup.
    Note: In production, use Alembic migrations instead of this.
    """
    # Uncomment the following lines only for initial setup or development
    # async with db.engine.begin() as conn:
    #     await conn.run_sync(db.Base.metadata.create_all)

if __name__ == "__main__":
    # Use uvloop for better performance if available
    try:
        import uvloop
        import asyncio
        asyncio.set_event_loop_policy(uvloop.EventLoopPolicy())
    except ImportError:
        pass  # uvloop not available, use default event loop
    
    # Run with uvicorn
    uvicorn.run(
        "app.main:app",
        host="0.0.0.0",
        port=8000,
        workers=4,
        log_level="info",
        reload=False,  # Set to True for development
        forwarded_allow_ips="*",
    )

from flask_limiter import Limiter
from flask_limiter.util import get_remote_address
from flask_sqlalchemy import SQLAlchemy

db = SQLAlchemy()

# Counts requests per IP address (kept in memory). The limits themselves are set on each route.
limiter = Limiter(key_func=get_remote_address, storage_uri="memory://")
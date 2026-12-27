"""Application settings - loaded ONLY from environment variables (and local .env)."""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.engine import URL


class Settings(BaseSettings):
    """All runtime configuration lives here. Nothing secret is hardcoded."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "kubepilot-ai"
    app_env: str = "local"

    # If DATABASE_URL is set (e.g. by pytest) it wins over the DB_* fields below.
    database_url: str | None = None

    db_host: str = "localhost"
    db_port: int = 3306
    db_user: str = "kubepilot"
    db_password: str = ""
    db_name: str = "kubepilot"

    @property
    def sqlalchemy_url(self) -> str | URL:
        if self.database_url:
            return self.database_url
        return URL.create(
            drivername="mysql+pymysql",
            username=self.db_user,
            password=self.db_password,
            host=self.db_host,
            port=self.db_port,
            database=self.db_name,
        )


@lru_cache
def get_settings() -> Settings:
    return Settings()

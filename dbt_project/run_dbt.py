import os
import shutil
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from dotenv import dotenv_values

PROJECT = Path(__file__).resolve().parent


def main():
    settings = dotenv_values(PROJECT.parent / ".env", interpolate=False)
    env = os.environ.copy()
    for field in ("HOST", "PORT", "NAME", "USER", "PASSWORD"):
        key = f"WAREHOUSE_DB_{field}"
        if not settings.get(key):
            raise SystemExit(f"Missing {key} in the repository .env file.")
        if field == "PASSWORD":
            env["DBT_ENV_SECRET_WAREHOUSE_PASSWORD"] = settings[key]
        else:
            env[key] = settings[key]

    if env["WAREHOUSE_DB_HOST"] not in ("localhost", "127.0.0.1", "::1"):
        raise SystemExit("Expected a local warehouse host.")
    if env["WAREHOUSE_DB_NAME"] != "retail_dw":
        raise SystemExit("Expected WAREHOUSE_DB_NAME=retail_dw.")

    dbt = Path(sys.executable).with_name("dbt.exe" if os.name == "nt" else "dbt")
    if not dbt.is_file():
        raise SystemExit("Activate the virtual environment containing dbt.")

    with TemporaryDirectory() as directory:
        shutil.copyfile(PROJECT / "profiles.example.yml", Path(directory) / "profiles.yml")
        env["DBT_PROFILES_DIR"] = directory
        env["DBT_SEND_ANONYMOUS_USAGE_STATS"] = "false"
        result = subprocess.run([str(dbt), *sys.argv[1:]], cwd=PROJECT, env=env)
        return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())

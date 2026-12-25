"""Generate credentials once from the backend directory."""
import os
import secrets

password = secrets.token_hex(24)
with os.fdopen(os.open('.tracker.env', os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'w') as f:
    f.write(f'EIDC_PASSWORD={password}\n')
    f.write(f'EIDC_DATABASE_URL=postgresql://eidc:{password}@127.0.0.1:15432/eidc\n')

"""Explicitly seed local preview users. Never run against a shared database."""
from sqlalchemy import text
from tracker.db import engine

def seed():
    if engine.url.host != '127.0.0.1' or engine.url.port != 15432:
        raise RuntimeError('Local EIDC database required')
    with engine.begin() as conn:
        if conn.scalar(text('SELECT count(*) FROM members')):
            return
        conn.execute(text("INSERT INTO members(name,role,demo) VALUES (:name,:role,true)"), [
            dict(name=name, role=role) for name, role in [
                ('Ananya Rao','Administrator'), ('Karthik S','Record Owner'),
                ('Priya Nair','Read-only'), ('Arjun Kumar','Team Member'), ('Meera V','Reviewer')
            ]
        ])

if __name__ == '__main__':
    seed()

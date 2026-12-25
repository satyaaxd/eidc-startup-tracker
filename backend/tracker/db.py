import os
from dotenv import load_dotenv
from sqlalchemy import create_engine

load_dotenv(".tracker.env")
engine = create_engine(os.environ["EIDC_DATABASE_URL"], pool_pre_ping=True)

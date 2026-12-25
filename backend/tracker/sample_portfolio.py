"""Insert one fictional portfolio into the isolated local EIDC preview."""
from datetime import datetime, timedelta

from sqlalchemy import text

from tracker.db import engine
from tracker.tasks import Task, ZONE, save_task

# Six use cases, each with eight distinct prototypes.
PROJECTS = [
    ('ECE', 'Campus teams find equipment faults only after users report them.',
     'Access to the instrumentation lab and a facilities mentor.',
     [('AeroSense','indoor air quality sensors'),('VoltEdge','power quality monitors'),
      ('AquaNova','water leak alarms'),('ThermoGrid','cold room temperature alerts'),
      ('FlowLine','pump vibration sensors'),('SoundGate','noise mapping stations'),
      ('LuxMeter','classroom lighting monitors'),('CellGuard','battery health loggers')]),
    ('CSE', 'Students miss campus opportunities because notices are scattered across channels.',
     'Student volunteers for usability trials and a product mentor.',
     [('SkillSpace','peer tutoring'),('StudyCircle','study groups'),('InternNest','internship openings'),
      ('CodeLane','coding workshops'),('LabLink','research projects'),('CampusPlay','sports trials'),
      ('OpenStage','cultural auditions'),('GradBridge','alumni mentoring')]),
    ('Mechanical', 'Small workshops lack affordable ways to recover usable offcuts and surplus materials.',
     'A fabrication partner for a small pilot and tooling cost review.',
     [('EcoThread','textile scraps'),('ReCircuit','circuit boards'),('PolyLoop','plastic shavings'),
      ('ForgeAgain','aluminium offcuts'),('BoxCycle','cardboard packaging'),('GlassArc','scrap glass'),
      ('TimberNest','wood scraps'),('RubberRoot','discarded tyres')]),
    ('AI & DS', 'Small operators cannot see which parts of their daily operations generate the most waste.',
     'An industry mentor and anonymised pilot data from a local business.',
     [('CarbonIQ','delivery routes'),('FoodGrid','cafeteria meals'),('WattWise','building energy use'),
      ('FreshBox','produce inventory'),('PureDrop','water consumption'),('LoopCart','product returns'),
      ('SolarSketch','rooftop solar output'),('PaperPeak','office printing')]),
    ('Biomedical', 'Clinic teams spend hours reconciling handwritten logs across departments.',
     'Workflow feedback from a clinic administrator using simulated records.',
     [('Medora','appointment queues'),('BioNest','lab consumables'),('CareBridge','referral handovers'),
      ('PulseDesk','equipment bookings'),('RehabMap','therapy room schedules'),('TrayTrack','instrument trays'),
      ('LensNote','optical supplies'),('WardWorks','facility requests')]),
    ('Agricultural', 'Grower cooperatives have limited visibility into shared supplies and services.',
     'Introductions to a grower cooperative and a field testing partner.',
     [('FarmLink','tool rentals'),('AgriVista','crop deliveries'),('SeedTrail','seed inventory'),
      ('OrchardHub','harvest schedules'),('SoilScope','soil testing visits'),('RainRelay','irrigation slots'),
      ('GreenLoop','compost collections'),('SproutNet','nursery stock')]),
]
WORK = [
    ('Documentation','Review pitch deck','Send feedback on the customer and revenue slides.'),
    ('Startup Verification','Collect validation documents','Request the missing pilot notes from the founder.'),
    ('Mentor Connect','Resolve mentor availability','Confirm a revised meeting slot with the mentor.'),
    ('Incubation Application','Finalize funding plan','Check the prototype budget with the finance mentor.'),
    ('Progress Review','Schedule pilot review','Agree on a review date with the pilot partner.'),
    ('Founder Follow-up','Confirm support needs','Ask the founder to prioritise the next two requests.'),
    ('Market / Customer Validation Support','Prepare interview guide','Review five questions with a potential user.'),
    ('Startup Assessment','Assess prototype readiness','Book a live demonstration with the faculty reviewer.'),
    ('Mentor Identification','Shortlist industry mentors','Share two relevant mentor profiles with the team.'),
    ('Registration Support','Check registration checklist','Verify which documents the team already has.'),
]


def seed():
    if (engine.url.host,engine.url.port,engine.url.database)!=('127.0.0.1',15432,'eidc'):
        raise RuntimeError('Only the local EIDC preview may be seeded.')
    now=datetime.now(ZONE)
    today=now.date()
    with engine.begin() as db:
        db.execute(text("LOCK TABLE startups IN SHARE ROW EXCLUSIVE MODE"))
        if db.scalar(text('SELECT count(*) FROM startups WHERE is_sample')):
            print('Sample portfolio already present. No changes.')
            return
        members={m.role:m for m in db.execute(text('SELECT * FROM members WHERE active AND demo')).mappings()}
        admin=members['Administrator']
        staff=[admin,members['Record Owner'],members['Team Member']]
        statuses=(['Support in Progress','Verification Pending','Initial Assessment','Incubation Application in Progress',
                   'Incubated','Founder Interested','Contacted','Under Incubation Review']+
                  ['Initial Assessment']*5+['Contacted']*5+['Verification Pending']*10+
                  ['Discovered']*15+['Incubated']+['On Hold']*4)
        # Interleave the six departments. Most recent records appear first.
        records=[]
        for j,status in enumerate(statuses):
            dept,problem,support,ideas=PROJECTS[j%6]
            name,topic=ideas[j//6]
            if db.scalar(text('SELECT id FROM startups WHERE lower(name)=lower(:name)'),{'name':name}):
                raise RuntimeError(f'Existing startup named {name}. No sample data committed.')
            month=next(k for k,n in enumerate([12,22,30,37,43,48]) if j<n)
            created=(now-timedelta(days=min(now.day-1,10+j)) if not month else
                     now.replace(day=1,hour=10)-timedelta(days=1))
            if month:
                created=created.replace(day=1)
                for _ in range(month-1):
                    created=(created-timedelta(days=1)).replace(day=1)
                created+=timedelta(days=j%23)
            founder=['Nila','Arun','Diya','Ravi','Sara','Vikram','Tara','Ishaan'][j//6]+' '+['Rajan','Das','Nair','Roy','Menon','Kumar'][j%6]
            stage='Pilot' if status=='Incubated' else 'Idea' if status=='Discovered' else 'Prototype' if j%2==0 else 'MVP'
            solution=[f'Install {topic} and send maintenance alerts to the facilities team.',
                      f'Organise {topic} in a searchable campus directory with opt-in reminders.',
                      f'Collect and sort {topic} into reusable batches for local workshops.',
                      f'Analyse {topic} to identify avoidable costs and track weekly savings.',
                      f'Provide a shared, timestamped dashboard for {topic}.',
                      f'Coordinate {topic} through a shared calendar and offline request log.'][j%6]
            values=dict(name=name,founder=founder,contact=name.lower()+'@example.invalid',
                        department=f'{dept} / Year {2+j%3}',problem=problem,solution=solution,support=support,
                        stage=stage,status=status,verification='Unverified' if status=='Discovered' else
                        'Partially verified' if status=='Verification Pending' else 'Verified',
                        owner=staff[j%2].id,actor=admin.id,created=created)
            key=db.scalar(text("""INSERT INTO startups
                (name,founder,contact,department,problem,solution,support,stage,status,verification,owner,
                 created_by,updated_by,created_at,updated_at,is_sample)
                VALUES (:name,:founder,:contact,:department,:problem,:solution,:support,:stage,:status,
                        :verification,:owner,:actor,:actor,:created,:created,true) RETURNING id"""), values)
            db.execute(text("""INSERT INTO startup_events(startup_id,actor,fields,status,verification,happened_at)
                VALUES (:key,:actor,ARRAY['sample registration'],:status,:verification,:created)"""),dict(values,key=key))
            records.append((key,created))
        for j,(key,created) in enumerate(records):
            cancelled=j in (44,46)
            closed=Task(startup_id=key,assignee=staff[j%3].id,category='Startup Discovery',
                        description='Schedule introductory call' if cancelled else 'Record founder introduction',
                        status='Cancelled' if cancelled else 'Completed',priority='Medium',
                        cancellation_reason='Founder requested a pause until the next term.' if cancelled else '',
                        completed_date=None if cancelled else created.date(),deadline=created.date(),
                        current_update='Call deferred.' if cancelled else 'Recorded the problem statement and support request.')
            todo=[closed]
            if j<30:
                cat,description,action=WORK[j%len(WORK)]
                state=['In Progress','Waiting','Blocked','In Progress','Waiting','Not Started'][j%6]
                todo.append(Task(startup_id=key,assignee=staff[j%3].id,category=cat,description=description,
                    status=state,priority=['High','Medium','Urgent','Low'][j%4],next_action=action,
                    deadline=today+timedelta(days=(-2 if j==0 else -1 if j<5 else (j-5)%8 if j<16 else j-8)),
                    waiting_on='Founder' if state=='Waiting' else '',follow_up=today if state=='Waiting' else None,
                    remarks='External reviewer has not confirmed availability.' if state=='Blocked' else '',
                    current_update='Request sent to the founding team.' if state=='Waiting' else ''))
            for task in todo:
                task_id=save_task(db,admin,task)['id']
                db.execute(text('UPDATE tasks SET created_at=:at,updated_at=:at WHERE id=:id'),dict(at=created,id=task_id))
                db.execute(text('UPDATE task_events SET happened_at=:at WHERE task_id=:id'),dict(at=created,id=task_id))
        print('Inserted 48 sample startups and 78 linked tasks.')


if __name__=='__main__':
    seed()

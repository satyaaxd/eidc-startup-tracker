"""Integration checks for the local preview database, rolled back after each test."""
import os
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

if not os.getenv("EIDC_TEST_LOCAL"):
    pytest.skip("Set EIDC_TEST_LOCAL=1 for the local PostgreSQL preview", allow_module_level=True)

from tracker.main import app, database, engine


@pytest.fixture()
def api(monkeypatch):
    monkeypatch.setenv("EIDC_LOCAL_DEMO", "1")
    with engine.connect() as conn:
        tx = conn.begin()
        # Keep demo fixtures isolated from enrolled users and browser sessions.
        for table in ("credentials", "auth_sessions", "login_limits", "invitations"):
            conn.execute(text(f"CREATE TEMP TABLE {table} (LIKE public.{table} INCLUDING ALL) ON COMMIT DROP"))
        app.dependency_overrides[database] = lambda: conn
        try:
            with TestClient(app) as client:
                yield client, conn
        finally:
            app.dependency_overrides.clear()
            tx.rollback()


def login(client, role):
    member = next(x for x in client.get("/api/demo").json() if x["role"] == role)
    token = client.post('/api/demo/' + str(member['id'])).json()['token']
    client.headers['Authorization'] = 'Bearer ' + token
    return member['id']


def test_permissions(api):
    c, db = api
    assert c.get('/api/workspace').status_code == 401
    owner = login(c, 'Record Owner')
    profile = dict(name='Fixture Rocket 123', owner=owner, contact='private')
    assert c.post('/api/startups', json=dict(profile,status='Incubated')).status_code == 403
    key = c.post('/api/startups', json=profile).json()['id']
    assert key.startswith('EIDC-STARTUP-')
    assert c.get('/api/workspace').json()['startups'][0]['contact'] == 'private'
    login(c, 'Read-only')
    assert 'contact' not in c.get('/api/workspace').json()['startups'][0]
    assert c.post('/api/startups', json=profile).status_code == 403
    assert c.put('/api/startups/' + key, json=profile).status_code == 403
    c.post('/api/logout')
    assert c.get('/api/workspace').status_code == 401


def test_review_and_audit(api):
    c, db = api
    owner = login(c, 'Administrator')
    profile = dict(name='Fixture Health 456', owner=owner)
    key = c.post('/api/startups', json=profile).json()['id']
    warning = c.post('/api/startups', json=dict(profile,name='FixtureHealth456'))
    assert warning.status_code == 409
    assert warning.json()['detail']['matches'][0]['id'] == key
    assert c.post('/api/startups', json=dict(profile,reviewed=[key])).json()['id'] != key
    update = dict(profile,version=1,status='Contacted')
    assert c.put('/api/startups/'+key, json=update).json()['id'] == key
    assert c.put('/api/startups/'+key, json=update).status_code == 409
    assert c.post('/api/startups', json=dict(profile,id='fake')).status_code == 422
    assert db.scalar(text("SELECT count(*) FROM startup_events WHERE startup_id=:id"),dict(id=key)) == 2


def make_task(c):
    owner = login(c, 'Administrator')
    key = c.post('/api/startups', json=dict(name='Example Orchid Fixture',owner=owner)).json()['id']
    return dict(startup_id=key, assignee=owner, category='Mentor Connect',
                description='Schedule review',priority='High',status='In Progress',
                next_action='Confirm date',deadline='2024-01-01')


def test_task_links_and_history(api):
    c, db = api
    t = make_task(c)
    startup = t['startup_id']
    second = c.post('/api/startups', json=dict(name='Other Example Fixture',owner=t['assignee'])).json()['id']
    assert c.post('/api/tasks',json=dict(t,startup_id='missing')).status_code == 422
    assert c.post('/api/tasks',json=dict(t,startup_name='alias')).status_code == 422
    a = c.post('/api/tasks',json=t).json()['id']
    b = c.post('/api/tasks',json=dict(t,description='Review notes')).json()['id']
    assert a != b and a.startswith('TASK-')
    assert c.put('/api/tasks/'+a,json=dict(t,version=1,startup_id=second)).status_code == 422
    assert c.put('/api/startups/'+startup,json=dict(name='Renamed Venture',owner=t['assignee'],version=1)).status_code == 200
    wait = dict(t,version=1,status='Waiting',waiting_on='Founder',follow_up='2024-02-01')
    assert c.put('/api/tasks/'+a,json=wait).status_code == 200
    assert c.put('/api/tasks/'+a,json=wait).status_code == 409
    data = c.get('/api/workspace').json()
    tasks = {r['id']:r for r in data['tasks'] if r['startup_id']==startup}
    assert set(tasks)=={a,b} and all(r['startup_name']=='Renamed Venture' for r in tasks.values())
    assert tasks[a]['flags']['overdue'] and tasks[a]['flags']['waiting_follow_up_due']
    assert c.put('/api/tasks/'+a,json=dict(t,version=2,status='Completed',completed_date=data['today'])).status_code == 200
    assert c.put('/api/tasks/'+b,json=dict(t,version=1,status='Cancelled',cancellation_reason='No longer needed')).status_code == 200
    data = c.get('/api/workspace').json()
    closed = [r for r in data['tasks'] if r['startup_id']==startup]
    assert len(closed)==2 and all(not any(r['flags'].values()) for r in closed)
    assert next(r for r in data['startups'] if r['id']==startup)['status']=='Discovered'
    assert [e['status'] for e in c.get('/api/tasks/'+a+'/history').json()]==['Completed','Waiting','In Progress']
    assert c.delete('/api/tasks/'+a).status_code in (404,405)


def test_task_validation_and_permissions(api):
    c, db = api
    t = make_task(c)
    for change in [dict(next_action=' '),dict(description=' '),dict(deadline=None),dict(assignee=99999),
                   dict(category='bad'),dict(priority='bad'),dict(status='Waiting'),dict(status='Blocked'),
                   dict(status='Completed'),dict(status='Cancelled'),dict(id='override')]:
        assert c.post('/api/tasks',json=dict(t,**change)).status_code == 422
    key = c.post('/api/tasks',json=dict(t,deadline=None,unscheduled_reason='Pending review')).json()['id']
    worker = login(c,'Team Member')
    mine = dict(t,assignee=worker)
    assert c.put('/api/tasks/'+key,json=dict(mine,version=1)).status_code == 403
    assert c.post('/api/tasks',json=t).status_code == 403
    work = c.post('/api/tasks',json=mine).json()['id']
    assert c.put('/api/tasks/'+work,json=dict(mine,version=1,status='Blocked',remarks='Missing documents')).status_code == 200
    login(c,'Read-only')
    assert c.put('/api/tasks/'+work,json=dict(mine,version=2)).status_code == 403
    assert c.post('/api/tasks',json=mine).status_code == 403


def test_profile_pdf(api):
    from io import BytesIO
    from pypdf import PdfReader
    c, db = api
    t = make_task(c)
    key = t['startup_id']
    path = f'/api/startups/{key}/profile.pdf'
    a = c.post('/api/tasks', json=t).json()['id']
    b = c.post('/api/tasks', json=dict(t, description='Archive notes', status='Cancelled', cancellation_reason='Duplicate meeting')).json()['id']
    update = dict(name='Test & <example>',owner=t['assignee'],version=1,contact='limited@example.invalid',
                  problem='A long problem statement. '*145,solution='Unique solution')
    assert c.put('/api/startups/'+key,json=update).status_code == 200
    def content():
        r = c.get(path)
        assert r.headers['content-type']=='application/pdf' and 'no-store' in r.headers['cache-control']
        return ' '.join(p.extract_text() for p in PdfReader(BytesIO(r.content)).pages)
    preview = f'/api/startups/{key}/profile-preview'
    def check_preview(allowed):
        import pymupdf
        from base64 import b64decode
        response=c.get(preview)
        assert response.status_code==200 and 'no-store' in response.headers['cache-control']
        payload=response.json()
        with pymupdf.open(stream=b64decode(payload['pdf']),filetype='pdf') as pdf:
            assert len(pdf)==len(payload['pages'])>=2
            assert ('limited@example.invalid' in ''.join(page.get_text() for page in pdf)) == allowed
            for page,image in zip(pdf,payload['pages']):
                assert page.get_pixmap(dpi=144,alpha=False).tobytes('png')==b64decode(image)
    check_preview(True)
    report=content()
    assert all(s in report for s in [key,a,b,'limited@example.invalid','Duplicate meeting','Unique solution'])
    assert 'AeroSense' not in report
    login(c,'Read-only')
    check_preview(False)
    redacted=content()
    assert 'limited@example.invalid' not in redacted and 'Founder contact' not in redacted
    assert a in redacted and b in redacted
    assert c.get('/api/startups/missing/profile.pdf').status_code==404
    c.post('/api/logout')
    assert c.get(path).status_code==401
    assert c.get(preview).status_code==401


def test_pitch_decks(api):
    import base64
    import io
    from reportlab.pdfgen.canvas import Canvas

    c, db = api
    owner = login(c, 'Record Owner')
    startup = c.post('/api/startups', json=dict(name='Deck fixture 8537', owner=owner)).json()['id']
    path = f'/api/startups/{startup}/pitch-deck'
    assert c.get(path).json() == {'version': 0}
    stream = io.BytesIO()
    canvas = Canvas(stream, pagesize=(960, 540))
    for label in ('Problem', 'Solution'):
        canvas.drawString(30, 320, label)
        canvas.showPage()
    canvas.save()
    pdf = stream.getvalue()

    def upload(version, body=pdf):
        return c.put(path, params={'version': version}, content=body,
                     headers={'Content-Type': 'application/pdf'})

    result = upload(0)
    assert result.json() == {'version': 1}
    assert upload(0).status_code == 409
    assert upload(1, b'not a PDF').status_code == 422
    assert upload(1, b'%PDF-broken').status_code == 422
    assert upload(1, b'x' * (10 * 1024 * 1024 + 1)).status_code == 413
    login(c, 'Read-only')
    assert c.get(path).status_code == upload(1).status_code == 403
    login(c, 'Administrator')
    deck = c.get(path).json()
    assert deck['version'] == 1
    assert base64.b64decode(deck['pdf']) == pdf
    assert len(deck['pages']) == 2
    assert base64.b64decode(deck['pages'][0]).startswith(b'\xff\xd8')
    assert upload(1).json() == {'version': 2}


def test_team_and_rules(api):
    c, db = api
    admin = login(c, 'Administrator')
    data = c.get('/api/workspace').json()
    rules = dict(data['settings'], timezone='UTC', stale_days=1, extra_categories=['Design help'])
    assert c.put('/api/settings', json=rules).status_code == 200
    assert c.put('/api/settings', json=rules).status_code == 409
    assert c.put('/api/settings', json=dict(rules, timezone='Nonsense')).status_code == 422
    member = dict(name='Fixture Designer', role='Team Member', active=True)
    assert c.post('/api/team', json=member).status_code == 200
    data = c.get('/api/workspace').json()
    assert 'Design help' in data['categories']
    new = next(m for m in data['team'] if m['name'] == member['name'])
    assert c.put(f'/api/team/{admin}', json=member).status_code == 403
    path = f"/api/team/{new['id']}"
    token = c.post(f"/api/demo/{new['id']}").json()['token']
    assert c.put(path, json=dict(member, active=False, version=1)).status_code == 200
    assert c.get('/api/workspace', headers={'Authorization':'Bearer '+token}).status_code == 401
    assert c.post(f"/api/demo/{new['id']}").status_code == 403
    assert len(c.get('/api/workspace').json()['admin_history']) >= 3
    login(c, 'Read-only')
    assert 'team' not in c.get('/api/workspace').json()
    assert c.post('/api/team', json=member).status_code == 403
    assert c.put('/api/settings', json=rules).status_code == 403


def test_activity_and_assignment_guards(api):
    c, db = api
    owner = login(c, 'Record Owner')
    key = c.post('/api/startups', json=dict(name='History fixture 932', owner=owner, contact='secret')).json()['id']
    login(c, 'Administrator')
    assert c.put(f'/api/team/{owner}', json=dict(name='Fixture User', role='Reviewer', active=True, version=1)).status_code == 409
    path = f'/api/startups/{key}/history'
    assert 'contact' in c.get(path).json()[0]['fields']
    login(c, 'Read-only')
    assert 'contact' not in c.get(path).json()[0]['fields']
    assert 'secret' not in c.get(path).text


def test_workflow_rules_and_timeline(api):
    c, db = api
    task = make_task(c)
    config = c.get('/api/workspace').json()['settings']
    config.update(timezone='UTC', stale_days=3, extra_categories=['Prototype review'])
    assert c.put('/api/settings', json=config).status_code == 200
    task['category'] = 'Prototype review'
    key = c.post('/api/tasks', json=task).json()['id']
    db.execute(text("UPDATE tasks SET updated_at=now()-interval '4 days' WHERE id=:key"), dict(key=key))

    def stale():
        return next(t for t in c.get('/api/workspace').json()['tasks'] if t['id']==key)['flags']['stale']

    assert stale()
    config.update(stale_days=5, version=config['version'] + 1)
    assert c.put('/api/settings', json=config).status_code == 200
    assert not stale()
    assert c.put('/api/settings', json=dict(config, version=config['version']+1, extra_categories=[])).status_code == 409
    events = c.get(f"/api/startups/{task['startup_id']}/history").json()
    assert {e['task_id'] for e in events} == {None, key}
    assert len(events) == 2


def test_monthly_report(api):
    c, db = api
    t = make_task(c)
    key = t['startup_id']
    db.execute(text("UPDATE startup_events SET happened_at='2024-01-01 00:00Z' WHERE startup_id=:id"),dict(id=key))
    for stamp, status in [('2024-01-31 18:30Z','Contacted'), ('2024-02-02 00:00Z','Founder Interested'),
                          ('2024-02-03 00:00Z','Contacted'), ('2024-02-29 18:30Z','Closed')]:
        db.execute(text("""INSERT INTO startup_events(startup_id,actor,fields,status,verification,happened_at)
                   VALUES (:id,:actor,ARRAY['status'],:status,'Verified',:stamp)"""),
                   dict(id=key,actor=t['assignee'],status=status,stamp=stamp))
    task = c.post('/api/tasks',json=dict(t,status='Completed',completed_date='2024-02-29')).json()['id']
    url = '/api/reports/monthly'
    args = dict(month='2024-02')
    groups = c.get(url,params=args).json()['groups']
    assert groups['Startup activity']['Founders contacted'].count(key)==1
    assert key not in groups['Startup activity']['Closed']
    assert key in groups['Startup activity']['Verified']
    assert task in groups['Completed by category']['Mentor Connect']
    csv = c.get(url+'.csv',params=args)
    assert csv.status_code==200 and task in csv.text
    assert c.get(url,params=dict(month='2024-13')).status_code==422
    login(c,'Read-only')
    assert c.get(url+'.csv',params=args).status_code==403


def test_password_accounts(api, monkeypatch):
    import secrets
    from tracker import auth
    c, db = api
    monkeypatch.delenv("EIDC_LOCAL_DEMO")
    monkeypatch.setenv("EIDC_ALLOW_SETUP", "1")
    monkeypatch.setattr(auth, "setup_allowed", lambda request, db: not auth.initialized(db))
    creds = dict(email="admin@example.test", password=secrets.token_urlsafe(24))
    assert c.get('/api/demo').status_code == 403
    assert c.get('/api/workspace').status_code == 401
    assert c.post('/api/auth/enroll', json=creds).status_code == 403
    c.headers['X-EIDC-Client'] = 'web'
    assert c.post('/api/auth/enroll', json=dict(creds,name="Admin",password="short")).status_code==422
    result=c.post('/api/auth/enroll', json=dict(creds,name="Admin"))
    assert result.status_code==200 and 'HttpOnly' in result.headers['set-cookie']
    assert c.post('/api/auth/enroll', json=dict(creds,name="Other")).status_code==403
    monkeypatch.setenv('EIDC_LOCAL_DEMO','1')
    assert c.get('/api/demo').status_code==403
    data=c.get('/api/workspace').json()
    assert data['user']['role']=='Administrator'
    member=next(m for m in data['team'] if m['role']=='Read-only')
    path=f"/api/team/{member['id']}/invite"
    code=c.post(path).json()['code']
    cookie=c.cookies.get(auth.COOKIE)
    assert c.post('/api/logout').status_code==200
    assert c.get('/api/workspace',headers={'Cookie':f'{auth.COOKIE}={cookie}'}).status_code==401
    assert c.post('/api/auth/login',json=creds,headers={'origin':'https://other.test'}).status_code==403
    assert c.post('/api/auth/login',json=creds).status_code==200
    old_cookie=c.cookies.get(auth.COOKIE)
    replacement=secrets.token_urlsafe(24)
    assert c.post('/api/auth/password',json=dict(current=creds['password'],replacement=replacement)).status_code==200
    assert c.cookies.get(auth.COOKIE)!=old_cookie
    c.post('/api/logout')
    assert c.post('/api/auth/login',json=creds).status_code==401
    creds['password']=replacement
    assert c.post('/api/auth/login',json=creds).status_code==200
    c.post('/api/logout')
    invited=dict(email="member@example.test",password=secrets.token_urlsafe(24),code=code)
    assert c.post('/api/auth/enroll',json=invited).status_code==200
    assert c.get('/api/workspace').json()['user']['role']=='Read-only'
    assert c.post(path).status_code==403
    assert c.post('/api/auth/enroll',json=invited).status_code==403
    db.execute(text("UPDATE auth_sessions SET expires=now()-interval '1 minute'"))
    assert c.get('/api/workspace').status_code==401
    for _ in range(8):
        assert c.post('/api/auth/login',json=dict(creds,password='wrong')).status_code==401
    assert c.post('/api/auth/login',json=creds).status_code==429


def test_google_workspace(api, monkeypatch):
    from tracker import auth
    c, db = api
    monkeypatch.delenv('EIDC_LOCAL_DEMO')
    monkeypatch.setattr(auth, 'setup_allowed', lambda request, db: not auth.initialized(db))
    c.headers['X-EIDC-Client']='web'
    url='/api/auth/google'
    payload={'credential':'test-assertion','setup':True}
    client='123-test.apps.googleusercontent.com'
    monkeypatch.setenv('EIDC_GOOGLE_CLIENT_ID',client)
    monkeypatch.delenv('EIDC_GOOGLE_DOMAINS', raising=False)
    assert c.post(url,json=payload).status_code==403
    monkeypatch.setenv('EIDC_GOOGLE_DOMAINS','college.example')
    config=c.get('/api/auth/status').json()['google']
    claims=dict(sub='stable-account',email='user@college.example',hd='college.example',
                name='College User',email_verified=True,nonce=config['nonce'])

    def verify(token, transport, audience):
        assert audience==client
        if token!='test-assertion':
            raise ValueError()
        return claims
    monkeypatch.setattr(auth.id_token,'verify_oauth2_token',verify)
    assert c.post(url,json=dict(payload,credential='bad')).status_code==401
    for key,value in [('hd',''), ('hd','other.example'), ('email_verified',False),
                      ('email','user@gmail.com'), ('nonce','wrong')]:
        original=claims[key]
        claims[key]=value
        assert c.post(url,json=payload).status_code in (401,403)
        claims[key]=original
    assert c.post(url,json=payload).status_code==200
    data=c.get('/api/workspace').json()
    assert data['user']['role']=='Administrator' and not data['user']['has_password']
    target=next(m for m in data['team'] if m['role']=='Reviewer')
    code=c.post(f"/api/team/{target['id']}/invite").json()['code']
    c.post('/api/logout')
    payload['setup']=False
    assert c.post(url,json=payload).status_code==401
    claims['nonce']=c.get('/api/auth/status').json()['google']['nonce']
    assert c.post(url,json=payload).status_code==200
    c.post('/api/logout')
    claims.update(nonce=c.get('/api/auth/status').json()['google']['nonce'],sub='other-user')
    assert c.post(url,json=payload).status_code==403
    claims['email']='review@college.example'
    assert c.post(url,json=payload).status_code==403
    assert c.post(url,json=dict(payload,code=code)).status_code==200
    assert c.get('/api/workspace').json()['user']['role']=='Reviewer'


def test_google_password_link(api, monkeypatch):
    import secrets
    from tracker import auth
    c, db = api
    monkeypatch.delenv('EIDC_LOCAL_DEMO')
    monkeypatch.setattr(auth, 'setup_allowed', lambda request, db: not auth.initialized(db))
    monkeypatch.setenv('EIDC_GOOGLE_CLIENT_ID','test.apps.googleusercontent.com')
    monkeypatch.setenv('EIDC_GOOGLE_DOMAINS','college.example')
    c.headers['X-EIDC-Client']='web'
    password=secrets.token_urlsafe(24)
    email='link@college.example'
    assert c.post('/api/auth/enroll',json=dict(name='Linked User',email=email,password=password)).status_code==200
    key=c.get('/api/workspace').json()['user']['id']
    c.post('/api/logout')
    nonce=c.get('/api/auth/status').json()['google']['nonce']
    claims=dict(sub='link-test',hd='college.example',email=email,email_verified=True,nonce=nonce)
    monkeypatch.setattr(auth.id_token,'verify_oauth2_token',lambda *args:claims)
    url='/api/auth/google'
    assert c.post(url,json=dict(credential='test')).status_code==409
    assert c.post(url,json=dict(credential='test',password='incorrect')).status_code==401
    assert c.post(url,json=dict(credential='test',password=password)).status_code==200
    assert c.get('/api/workspace').json()['user']['id']==key
    c.post('/api/logout')
    claims['nonce']=c.get('/api/auth/status').json()['google']['nonce']
    assert c.post(url,json=dict(credential='test')).status_code==200
    db.execute(text('UPDATE members SET active=false WHERE id=:key'),dict(key=key))
    assert c.get('/api/workspace').status_code==401
    claims['nonce']=c.get('/api/auth/status').json()['google']['nonce']
    assert c.post(url,json=dict(credential='test')).status_code==403

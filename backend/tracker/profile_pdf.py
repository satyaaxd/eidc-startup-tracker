"""Build an in-memory profile report from the requesting member's permitted data."""
from base64 import b64encode
from threading import Lock
import pymupdf
from datetime import datetime
from io import BytesIO
from pathlib import Path
from xml.sax.saxutils import escape

from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, HRFlowable, PageBreak

from tracker.tasks import ZONE

REGULAR, BOLD = 'Helvetica', 'Helvetica-Bold'
for regular, bold in [
    ('/System/Library/Fonts/Supplemental/Arial Unicode.ttf','/System/Library/Fonts/Supplemental/Arial Bold.ttf'),
    ('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf','/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
]:
    if Path(regular).exists() and Path(bold).exists():
        REGULAR,BOLD='ReportRegular','ReportBold'
        pdfmetrics.registerFont(TTFont(REGULAR,regular))
        pdfmetrics.registerFont(TTFont(BOLD,bold))
        break


def render_profile(startup, tasks, members, zone=ZONE):
    stream=BytesIO()
    doc=SimpleDocTemplate(stream,pagesize=A4,leftMargin=40,rightMargin=40,topMargin=78,bottomMargin=58,
                          title=f"{startup['id']} - Startup profile",author='EIDC')
    timestamp=datetime.now(zone).strftime('%d %b %Y, %H:%M %Z')
    width,height=A4
    story=[]

    def page(canvas, document):
        canvas.saveState()
        canvas.setFillColor(HexColor('#111214'))
        canvas.rect(0,height-53,width,53,fill=1,stroke=0)
        canvas.setFillColor(HexColor('#ed2129'))
        canvas.rect(0,height-56,width,3,fill=1,stroke=0)
        canvas.setFillColorRGB(1,1,1)
        canvas.setFont(BOLD,15)
        canvas.drawString(45,height-33,'EIDC   /   Startup Tracker')
        canvas.setFont(BOLD,10)
        canvas.drawRightString(width-45,height-32,('SAMPLE   /   ' if startup['is_sample'] else '')+startup['id'])
        canvas.setStrokeColor(HexColor('#dadce2'))
        canvas.line(45,44,width-45,44)
        canvas.setFont(REGULAR,9)
        canvas.setFillColor(HexColor('#4d5562'))
        canvas.drawString(45,27,'Internal use only    /    Generated '+timestamp)
        canvas.drawRightString(width-45,27,f'Page {document.page}')
        canvas.restoreState()

    def para(value,size=10.5,bold=False,color='#20242c',before=0,after=4,keep=False):
        style=ParagraphStyle('item',fontName=BOLD if bold else REGULAR,fontSize=size,
            leading=size*1.35,textColor=HexColor(color),spaceBefore=before,spaceAfter=after,
            keepWithNext=keep,splitLongWords=True,allowOrphans=True,allowWidows=True)
        story.append(Paragraph(escape(str(value)).replace('\n','<br/>'),style))

    def section(title):
        para(title,14,True,'#a61720',10,6,True)

    def field(label,value):
        if value is None or value=='':
            return
        if isinstance(value,datetime):
            value=value.astimezone(zone).strftime('%d %b %Y, %H:%M %Z')
        para(label,9,True,'#505969',4,1,True)
        para(value)

    s=startup
    para(s['name'],24,True)
    para('   /   '.join([s['stage'],s['status'],s['verification']]),11,True,'#a61720')
    section('Founder and ownership')
    field('Founder',s['founder'] or 'Not recorded')
    if 'contact' in s:
        field('Founder contact',s['contact'] or 'Not recorded')
    field('Department / year',s['department'] or 'Not recorded')
    field('Record owner',s['owner_name'])
    section('Venture overview')
    for key,label in [('problem','Problem'),('solution','Solution'),('support','Support required')]:
        field(label,s[key] or 'Not recorded')
    section('Record details')
    field('Created by '+members[s['created_by']],s['created_at'])
    field('Last updated by '+members[s['updated_by']],s['updated_at'])
    section(f'Incubation tasks ({len(tasks)})')
    para('    /    '.join(f"{status}: {sum(t['status']==status for t in tasks)}"
                            for status in sorted({t['status'] for t in tasks})) or 'No linked tasks.')
    if tasks:
        story.append(PageBreak())
        para('Linked tasks',20,True)
        para(s['name'],12,False,'#505969')
    for task in tasks:
        section(task['id']+'   /   '+task['status'])
        para(task['description'],12,True)
        para('   /   '.join([task['assignee_name'],task['category'],task['priority']+' priority']))
        for key,label in [('next_action','Next action'),('current_update','Current update'),
            ('start_date','Start date'),('deadline','Deadline'),('unscheduled_reason','Unscheduled reason'),
            ('completed_date','Completion date'),('progress_level','Progress level'),
            ('waiting_on','Waiting on'),('follow_up','Follow-up date'),('remarks','Remarks / blocker'),
            ('cancellation_reason','Cancellation reason')]:
            field(label,task[key])
        field('Created by '+members[task['created_by']],task['created_at'])
        field('Last updated by '+members[task['updated_by']],task['updated_at'])
        story.extend([Spacer(1,5),HRFlowable(width='100%',color=HexColor('#dadce2'))])
    doc.build(story,onFirstPage=page,onLaterPages=page)
    return stream.getvalue()


# Serialize access to MuPDF across FastAPI worker threads.

_render_lock = Lock()


def preview_bundle(document: bytes):
    """Rasterize only server-generated pages, from the exact PDF offered for download."""
    with _render_lock, pymupdf.open(stream=document, filetype="pdf") as pdf:
        pages = [
            b64encode(page.get_pixmap(dpi=144, alpha=False).tobytes("png")).decode("ascii")
            for page in pdf
        ]
    return {"pdf": b64encode(document).decode("ascii"), "pages": pages}

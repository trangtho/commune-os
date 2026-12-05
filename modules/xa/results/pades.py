# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
"""PAdES detached CMS signing; demonstration trust root only, no legal claims."""
from io import BytesIO
from xml.sax.saxutils import escape

MAX_PDF = 15 * 1024 * 1024


def make_pdf(context, font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'):
    from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.lib.pagesizes import A4
    pdfmetrics.registerFont(TTFont('CommuneResult', font))
    style = ParagraphStyle('body', fontName='CommuneResult', fontSize=11, leading=18)
    heading = ParagraphStyle('heading', parent=style, fontSize=17, leading=25)
    out = BytesIO()
    rows = [('Mã hồ sơ', context['id']), ('Đơn vị tiếp nhận', context['tenant_code']),
            ('Thủ tục', context['title']), ('Thời điểm hoàn thành', context['completed_at'])]
    story = [Paragraph('COMMUNEOS — PHIẾU KẾT QUẢ MÔ PHỎNG', heading), Spacer(1, 16),
             Paragraph('Bản demo kỹ thuật; KHÔNG CÓ GIÁ TRỊ PHÁP LÝ. Chữ ký chỉ xác nhận tính toàn vẹn trong phạm vi CA thử nghiệm.', style), Spacer(1, 16)]
    for label, value in rows:
        story.append(Paragraph(escape(label + ': ' + str(value)[:500]), style))
        story.append(Spacer(1, 8))
    SimpleDocTemplate(out, pagesize=A4, title='CommuneOS demo result').build(story)
    return out.getvalue()


def sign_pdf(pdf, p12_file, password):
    from pyhanko.sign import signers, fields
    from pyhanko.pdf_utils.incremental_writer import IncrementalPdfFileWriter
    signer = signers.SimpleSigner.load_pkcs12(str(p12_file), passphrase=password.encode())
    if signer is None:
        raise ValueError('Cannot load signing certificate')
    metadata = signers.PdfSignatureMetadata(field_name='CommuneOSDemoSignature',
                                             subfilter=fields.SigSeedSubFilter.PADES,
                                             reason='CommuneOS demo integrity')
    result = signers.sign_pdf(IncrementalPdfFileWriter(BytesIO(pdf)), metadata, signer=signer)
    return result.getvalue()


def verify_pdf(pdf, root_file):
    from pyhanko.pdf_utils.reader import PdfFileReader
    from pyhanko.keys import load_cert_from_pemder
    from pyhanko.sign.validation import validate_pdf_signature
    from pyhanko.sign.validation.status import SignatureCoverageLevel
    from pyhanko_certvalidator import ValidationContext
    if len(pdf) > MAX_PDF or not pdf.startswith(b'%PDF-'):
        return False
    try:
        reader = PdfFileReader(BytesIO(pdf))
        sigs = reader.embedded_signatures
        if len(sigs) != 1 or str(sigs[0].sig_object.get('/SubFilter')) != '/ETSI.CAdES.detached':
            return False
        vc = ValidationContext(trust_roots=[load_cert_from_pemder(str(root_file))], allow_fetching=False,
                               revocation_mode='soft-fail')
        status = validate_pdf_signature(sigs[0], vc)
        return bool(status.bottom_line and status.coverage == SignatureCoverageLevel.ENTIRE_FILE)
    except Exception:
        return False

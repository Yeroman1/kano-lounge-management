import PDFDocument from 'pdfkit';

import { ReportDateRange, formatAddisDateTime } from './reporting.dates';
import { ReportExportFormat, ReportKey } from './reporting.schemas';
import { REPORT_TIMEZONE } from './reporting.dates';

export interface ExportLabelValue {
  label: string;
  value: string;
}

export interface ReportExportDocument {
  report: ReportKey;
  title: string;
  generatedAt: string;
  timezone: string;
  currency: 'ETB';
  range?: ReportDateRange;
  filters: ExportLabelValue[];
  summary: ExportLabelValue[];
  columns: string[];
  rows: string[][];
  totalRows: number;
  truncated: boolean;
  notes: string[];
  filenameBase: string;
}

function csvCell(value: string): string {
  if (/[",\r\n]/.test(value)) {
    return `"${value.replace(/"/g, '""')}"`;
  }
  return value;
}

export function renderReportCsv(document: ReportExportDocument): Buffer {
  const lines: string[] = [];
  const row = (cells: string[]) => lines.push(cells.map(csvCell).join(','));

  row(['Report', document.title]);
  row(['Generated at', formatAddisDateTime(document.generatedAt)]);
  row(['Timezone', document.timezone]);
  row(['Currency', document.currency]);
  if (document.range) {
    row(['From date', document.range.fromDate]);
    row(['To date', document.range.toDate]);
    row(['Preset', document.range.preset ?? 'custom']);
    row(['From (UTC)', document.range.from]);
    row(['To (UTC, exclusive)', document.range.to]);
  }
  for (const filter of document.filters) {
    row(['Filter - ' + filter.label, filter.value]);
  }
  for (const item of document.summary) {
    row(['Summary - ' + item.label, item.value]);
  }
  row(['Matching rows', String(document.totalRows)]);
  row(['Exported rows', String(document.rows.length)]);
  row(['Truncated', document.truncated ? 'yes' : 'no']);
  for (const note of document.notes) {
    row(['Note', note]);
  }

  lines.push('');
  row(document.columns);
  for (const dataRow of document.rows) {
    row(dataRow);
  }

  return Buffer.from('\uFEFF' + lines.join('\r\n') + '\r\n', 'utf8');
}

const PAGE_MARGIN = 36;
const FOOTER_HEIGHT = 24;
const MAX_COLUMN_WIDTH = 150;

export function renderReportPdf(document: ReportExportDocument): Promise<Buffer> {
  return new Promise<Buffer>((resolve, reject) => {
    const pdf = new PDFDocument({
      size: 'A4',
      margin: PAGE_MARGIN,
      compress: false,
      bufferPages: true,
      info: {
        Title: `Kano Lounge - ${document.title}`,
        Author: 'Kano Lounge Management System',
        Subject: document.range
          ? `${document.range.fromDate} to ${document.range.toDate} (${document.timezone})`
          : `Current snapshot (${document.timezone})`,
      },
    });

    const chunks: Buffer[] = [];
    pdf.on('data', (chunk: Buffer) => chunks.push(chunk));
    pdf.on('error', reject);
    pdf.on('end', () => resolve(Buffer.concat(chunks)));

    const pageWidth =
      pdf.page.width - pdf.page.margins.left - pdf.page.margins.right;
    const pageBottom = () =>
      pdf.page.height - pdf.page.margins.bottom - FOOTER_HEIGHT;

    pdf.font('Helvetica-Bold').fontSize(16).text('Kano Lounge', {
      align: 'center',
    });
    pdf.font('Helvetica').fontSize(11).text('Kano Lounge Management System', {
      align: 'center',
    });
    pdf.moveDown(0.4);
    pdf.font('Helvetica-Bold').fontSize(13).text(document.title, {
      align: 'center',
    });
    pdf.moveDown(0.5);

    pdf.fontSize(8.5);
    const metaLine = (label: string, value: string) => {
      pdf.font('Helvetica-Bold').text(`${label}: `, { continued: true });
      pdf.font('Helvetica').text(value);
    };
    metaLine('Generated at', formatAddisDateTime(document.generatedAt));
    metaLine('Timezone', document.timezone);
    metaLine('Currency', document.currency);
    if (document.range) {
      metaLine(
        'Date range',
        `${document.range.fromDate} to ${document.range.toDate} (inclusive, Addis Ababa calendar dates)`,
      );
      metaLine('Preset', document.range.preset ?? 'custom');
      metaLine(
        'UTC bounds',
        `[${document.range.from}, ${document.range.to})`,
      );
    } else {
      metaLine('Scope', 'Current snapshot (not date filtered)');
    }
    for (const filter of document.filters) {
      metaLine(`Filter - ${filter.label}`, filter.value);
    }

    pdf.moveDown(0.4);
    pdf.font('Helvetica-Bold').fontSize(10).text('Summary');
    pdf.fontSize(8.5);
    for (const item of document.summary) {
      pdf.font('Helvetica-Bold').text(`${item.label}: `, { continued: true });
      pdf.font('Helvetica').text(item.value);
    }
    pdf.font('Helvetica').fontSize(8).text(
      `Matching rows: ${document.totalRows}   Exported rows: ${document.rows.length}   Truncated: ${document.truncated ? 'yes' : 'no'}`,
    );
    if (document.truncated) {
      pdf
        .font('Helvetica-Oblique')
        .fillColor('#9a3412')
        .text(
          `Only the first ${document.rows.length} rows are included in this export. Apply narrower filters to reduce the result set.`,
        )
        .fillColor('#000000');
    }
    for (const note of document.notes) {
      pdf.font('Helvetica-Oblique').fontSize(7.5).text(note, {
        width: pageWidth,
      });
    }
    pdf.moveDown(0.7);

    const columnCount = Math.max(document.columns.length, 1);
    const baseWidth = pageWidth / columnCount;
    const columnWidths = document.columns.map((column) => {
      const weight = column.length > 20 ? 1.15 : column.length < 8 ? 0.75 : 1;
      return Math.min(baseWidth * weight, MAX_COLUMN_WIDTH);
    });
    const totalWidth = columnWidths.reduce((sum, width) => sum + width, 0);
    const scale = pageWidth / totalWidth;
    const widths = columnWidths.map((width) => width * scale);
    const font = (bold: boolean) =>
      pdf.font(bold ? 'Helvetica-Bold' : 'Helvetica').fontSize(7);

    const drawHeader = () => {
      const rowHeight = 16;
      let x = pdf.page.margins.left;
      const y = pdf.y;
      pdf.save().rect(x, y, pageWidth, rowHeight).fill('#f1efe9').restore();
      pdf.fillColor('#1f1f1f');
      document.columns.forEach((column, index) => {
        font(true).text(column, x + 3, y + 4, {
          width: widths[index] - 6,
          height: rowHeight - 4,
          ellipsis: true,
          lineBreak: false,
        });
        x += widths[index];
      });
      pdf.y = y + rowHeight;
    };

    drawHeader();
    pdf.font('Helvetica');

    for (const dataRow of document.rows) {
      const cells = document.columns.map((_, index) => dataRow[index] ?? '');
      const rowHeight =
        Math.max(
          ...cells.map(
            (cell, index) =>
              pdf
                .font('Helvetica')
                .fontSize(7)
                .heightOfString(cell, { width: widths[index] - 6 }) + 5,
          ),
          14,
        );
      if (pdf.y + rowHeight > pageBottom()) {
        pdf.addPage();
        pdf.y = pdf.page.margins.top;
        drawHeader();
      }
      const y = pdf.y;
      let x = pdf.page.margins.left;
      cells.forEach((cell, index) => {
        pdf
          .font('Helvetica')
          .fontSize(7)
          .fillColor('#1f1f1f')
          .text(cell, x + 3, y + 3, {
            width: widths[index] - 6,
            height: rowHeight - 2,
            ellipsis: true,
          });
        x += widths[index];
      });
      pdf
        .save()
        .strokeColor('#dddddd')
        .lineWidth(0.4)
        .moveTo(pdf.page.margins.left, y + rowHeight)
        .lineTo(pdf.page.margins.left + pageWidth, y + rowHeight)
        .stroke()
        .restore();
      pdf.y = y + rowHeight;
    }

    if (document.rows.length === 0) {
      pdf
        .font('Helvetica-Oblique')
        .fontSize(8.5)
        .text('No matching records for the selected filters.');
    }

    const range = pdf.bufferedPageRange();
    for (let index = 0; index < range.count; index += 1) {
      pdf.switchToPage(range.start + index);
      const savedBottom = pdf.page.margins.bottom;
      pdf.page.margins.bottom = 0;
      pdf
        .font('Helvetica')
        .fontSize(7)
        .fillColor('#666666')
        .text(
          `Kano Lounge Management System | ${document.title} | ${REPORT_TIMEZONE} | Page ${index + 1} of ${range.count}`,
          pdf.page.margins.left,
          pdf.page.height - 24,
          {
            width:
              pdf.page.width -
              pdf.page.margins.left -
              pdf.page.margins.right,
            align: 'center',
            lineBreak: false,
          },
        );
      pdf.page.margins.bottom = savedBottom;
    }

    pdf.end();
  });
}

export async function renderReportExport(
  document: ReportExportDocument,
  format: ReportExportFormat,
): Promise<Buffer> {
  if (format === 'pdf') {
    return renderReportPdf(document);
  }
  return renderReportCsv(document);
}

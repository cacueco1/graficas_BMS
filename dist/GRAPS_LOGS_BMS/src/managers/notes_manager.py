# -*- coding: utf-8 -*-
"""Notes Manager - CRUD for notes with support for markdown, PDF, Excel and images."""

import os
import re
import html as html_mod
import tempfile
import markdown
from PySide6.QtCore import QObject, Signal, Slot

# ── Supported file extensions by category ──
_MD_EXTS = {'.md', '.txt'}
_PDF_EXTS = {'.pdf'}
_EXCEL_EXTS = {'.xlsx', '.xls'}
_IMAGE_EXTS = {'.png', '.jpg', '.jpeg', '.gif', '.bmp', '.svg', '.webp'}
_ALL_EXTS = _MD_EXTS | _PDF_EXTS | _EXCEL_EXTS | _IMAGE_EXTS


class NotesManager(QObject):
    notesChanged = Signal()

    def __init__(self, notes_dir: str, parent=None):
        super().__init__(parent)
        self._notes_dir = notes_dir
        os.makedirs(self._notes_dir, exist_ok=True)
        self._temp_dir = tempfile.mkdtemp(prefix="graps_notes_")

    # ── helpers ──

    @staticmethod
    def _file_type(filename: str) -> str:
        ext = os.path.splitext(filename)[1].lower()
        if ext in _MD_EXTS:    return "md"
        if ext in _PDF_EXTS:   return "pdf"
        if ext in _EXCEL_EXTS: return "excel"
        if ext in _IMAGE_EXTS: return "image"
        return "unknown"

    def _safe_filename(self, filename: str) -> str:
        """Sanitize filename to prevent path traversal."""
        name = os.path.basename(filename)
        name = re.sub(r'[<>:"/\\|?*]', '_', name)
        return name if name else "untitled.md"

    # ── CRUD ──

    @Slot(result="QVariantList")
    def listNotes(self):
        """Return list of {name, filename, modified, fileType} for all supported files."""
        notes = []
        try:
            for f in sorted(os.listdir(self._notes_dir)):
                ext = os.path.splitext(f)[1].lower()
                if ext not in _ALL_EXTS:
                    continue
                path = os.path.join(self._notes_dir, f)
                if not os.path.isfile(path):
                    continue
                stat = os.stat(path)
                notes.append({
                    "filename": f,
                    "name": os.path.splitext(f)[0],
                    "modified": int(stat.st_mtime),
                    "fileType": self._file_type(f),
                })
        except OSError:
            pass
        return notes

    @Slot(str, result=str)
    def readNote(self, filename: str) -> str:
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        try:
            with open(path, "r", encoding="utf-8") as f:
                return f.read()
        except OSError:
            return ""

    @Slot(str, str, result=bool)
    def saveNote(self, filename: str, content: str) -> bool:
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        try:
            with open(path, "w", encoding="utf-8") as f:
                f.write(content)
            self.notesChanged.emit()
            return True
        except OSError:
            return False

    @Slot(str, result=bool)
    def createNote(self, name: str) -> bool:
        safe = self._safe_filename(name + ".md")
        path = os.path.join(self._notes_dir, safe)
        if os.path.exists(path):
            return False
        try:
            tpl = (f"# {name}\n\n"
                   "## Subtitulo\n\n"
                   "Escribe aqui tu contenido. Markdown permite dar formato al texto de forma sencilla.\n\n"
                   "### Guia rapida de Markdown\n\n"
                   "**Texto en negrita** se escribe con doble asterisco: `**texto**`\n\n"
                   "*Texto en cursiva* se escribe con un asterisco: `*texto*`\n\n"
                   "#### Listas\n\n"
                   "- Elemento 1\n"
                   "- Elemento 2\n"
                   "- Elemento 3\n\n"
                   "#### Bloques de codigo\n\n"
                   "```\n"
                   "codigo aqui\n"
                   "```\n\n"
                   "> Las citas se escriben con el simbolo mayor-que\n\n"
                   "#### Enlaces\n\n"
                   "[Texto del enlace](https://ejemplo.com)\n\n"
                   "---\n\n"
                   "Puedes borrar esta guia y empezar a escribir tu propia nota.\n")
            with open(path, "w", encoding="utf-8") as f:
                f.write(tpl)
            self.notesChanged.emit()
            return True
        except OSError:
            return False

    @Slot(str, result=bool)
    def deleteNote(self, filename: str) -> bool:
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        try:
            os.remove(path)
            self.notesChanged.emit()
            return True
        except OSError:
            return False

    @Slot(str, str, result=bool)
    def renameNote(self, old_filename: str, new_name: str) -> bool:
        old_safe = self._safe_filename(old_filename)
        new_ext = os.path.splitext(old_filename)[1] or ".md"
        new_safe = self._safe_filename(new_name + new_ext)
        old_path = os.path.join(self._notes_dir, old_safe)
        new_path = os.path.join(self._notes_dir, new_safe)
        if not os.path.exists(old_path) or os.path.exists(new_path):
            return False
        try:
            os.rename(old_path, new_path)
            self.notesChanged.emit()
            return True
        except OSError:
            return False

    # ── Markdown ──

    @Slot(str, result=str)
    def renderMarkdown(self, md_text: str) -> str:
        return self._md_to_html(md_text)

    @staticmethod
    def _md_to_html(md: str) -> str:
        return markdown.markdown(
            md,
            extensions=[
                "tables",
                "fenced_code",
                "codehilite",
                "toc",
                "nl2br",
                "sane_lists",
            ],
            extension_configs={
                "codehilite": {"css_class": "code", "guess_lang": False},
            },
        )

    # ── PDF ──

    @Slot(str, result=int)
    def getPdfPageCount(self, filename: str) -> int:
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        try:
            import fitz
            doc = fitz.open(path)
            count = len(doc)
            doc.close()
            return count
        except Exception:
            return 0

    @Slot(str, int, result=str)
    def renderPdfPage(self, filename: str, page_num: int) -> str:
        """Render a single PDF page to a temp PNG and return its file:// URL."""
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        try:
            import fitz
            doc = fitz.open(path)
            if page_num < 0 or page_num >= len(doc):
                doc.close()
                return ""
            page = doc[page_num]
            mat = fitz.Matrix(2.0, 2.0)
            pix = page.get_pixmap(matrix=mat)
            out_name = re.sub(r'[^a-zA-Z0-9_.-]', '_', safe) + f"_p{page_num}.png"
            out_path = os.path.join(self._temp_dir, out_name)
            pix.save(out_path)
            doc.close()
            return "file:///" + out_path.replace("\\", "/")
        except Exception:
            return ""

    # ── Excel ──

    @Slot(str, result=str)
    def renderExcel(self, filename: str) -> str:
        """Render an Excel file as an HTML table string."""
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        try:
            import openpyxl
            wb = openpyxl.load_workbook(path, read_only=True, data_only=True)
            parts = []
            for sheet_name in wb.sheetnames:
                ws = wb[sheet_name]
                parts.append(f"<h2>{html_mod.escape(sheet_name)}</h2>")
                parts.append("<table><thead>")
                first_row = True
                for row in ws.iter_rows(values_only=True):
                    if first_row:
                        parts.append("<tr>")
                        for cell in row:
                            val = html_mod.escape(str(cell)) if cell is not None else ""
                            parts.append(f"<th>{val}</th>")
                        parts.append("</tr></thead><tbody>")
                        first_row = False
                    else:
                        parts.append("<tr>")
                        for cell in row:
                            val = html_mod.escape(str(cell)) if cell is not None else ""
                            parts.append(f"<td>{val}</td>")
                        parts.append("</tr>")
                if first_row:
                    parts.append("<tr><td>Hoja vacia</td></tr></thead><tbody>")
                parts.append("</tbody></table>")
            wb.close()
            return "".join(parts)
        except Exception as e:
            return f"<p style='color:#ef4444'>Error al leer Excel: {html_mod.escape(str(e))}</p>"

    # ── Image / generic file path ──

    @Slot(str, result=str)
    def getFilePath(self, filename: str) -> str:
        """Return file:// URL for an image or other file in the notes folder."""
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        if os.path.isfile(path):
            return "file:///" + path.replace("\\", "/")
        return ""

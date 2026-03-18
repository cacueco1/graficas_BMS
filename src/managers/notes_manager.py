# -*- coding: utf-8 -*-
"""Notes Manager - CRUD for markdown notes stored in notes/ folder."""

import os
import re
import markdown
from PySide6.QtCore import QObject, Signal, Slot


class NotesManager(QObject):
    notesChanged = Signal()

    def __init__(self, notes_dir: str, parent=None):
        super().__init__(parent)
        self._notes_dir = notes_dir
        os.makedirs(self._notes_dir, exist_ok=True)

    @Slot(result="QVariantList")
    def listNotes(self):
        """Return list of {name, filename, modified} for all .md files in notes/."""
        notes = []
        try:
            for f in sorted(os.listdir(self._notes_dir)):
                if f.lower().endswith(".md"):
                    path = os.path.join(self._notes_dir, f)
                    stat = os.stat(path)
                    notes.append({
                        "filename": f,
                        "name": os.path.splitext(f)[0],
                        "modified": int(stat.st_mtime),
                    })
        except OSError:
            pass
        return notes

    @Slot(str, result=str)
    def readNote(self, filename: str) -> str:
        """Read the contents of a note file."""
        safe = self._safe_filename(filename)
        path = os.path.join(self._notes_dir, safe)
        try:
            with open(path, "r", encoding="utf-8") as f:
                return f.read()
        except OSError:
            return ""

    @Slot(str, str, result=bool)
    def saveNote(self, filename: str, content: str) -> bool:
        """Save content to a note file. Creates it if it doesn't exist."""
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
        """Create a new empty note. name is without .md extension."""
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
        """Delete a note file."""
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
        """Rename a note. new_name is without .md extension."""
        old_safe = self._safe_filename(old_filename)
        new_safe = self._safe_filename(new_name + ".md")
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

    @Slot(str, result=str)
    def renderMarkdown(self, md_text: str) -> str:
        """Convert markdown to HTML for preview rendering."""
        html = self._md_to_html(md_text)
        return html

    def _safe_filename(self, filename: str) -> str:
        """Sanitize filename to prevent path traversal."""
        name = os.path.basename(filename)
        name = re.sub(r'[<>:"/\\|?*]', '_', name)
        return name if name else "untitled.md"

    @staticmethod
    def _md_to_html(md: str) -> str:
        """Convert markdown to HTML using the markdown library."""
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

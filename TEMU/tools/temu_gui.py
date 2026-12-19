#!/usr/bin/env python3
"""
TEMU Graphical User Interface (Inspired by QtSpim & MARS)
Built with Python standard library tkinter (zero third-party dependencies, Windows & Linux).
Directly drives the compiled TEMU backend (`build/temu.exe` or `build/temu`) via interactive pipes.
"""

import re
import struct
import subprocess
import sys
import tkinter as tk
from pathlib import Path
from tkinter import filedialog, messagebox, ttk

from asm_mips import DATA_BASE, TEXT_BASE, assemble, disasm_word

TEMU_DIR = Path(__file__).resolve().parent.parent
TEMU_BIN = TEMU_DIR / "build" / ("temu.exe" if sys.platform == "win32" else "temu")
SRC_DIR = TEMU_DIR / "mips_sc" / "src"
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")


class TemuBackend:
    """Interactive subprocess controller for the native TEMU simulator."""

    def __init__(self):
        self.proc = None

    def is_running(self) -> bool:
        return self.proc is not None and self.proc.poll() is None

    def start(self, program_name: str) -> str:
        self.stop()
        if not TEMU_BIN.exists():
            raise FileNotFoundError(f"TEMU executable not found: {TEMU_BIN}\nPlease build TEMU first.")
        self.proc = subprocess.Popen(
            [str(TEMU_BIN), program_name],
            cwd=str(TEMU_DIR),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            bufsize=0,
        )
        return self._read_until_prompt()

    def send_cmd(self, cmd: str) -> str:
        if not self.is_running():
            return "TEMU is not running. Please load or reset a program.\n"
        self.proc.stdin.write((cmd + "\n").encode("utf-8"))
        self.proc.stdin.flush()
        if cmd.strip() == "q":
            self.stop()
            return ""
        return self._read_until_prompt()

    def _read_until_prompt(self) -> str:
        buf = bytearray()
        prompt = b"(temu) "
        while True:
            ch = self.proc.stdout.read(1)
            if not ch:
                break
            buf.extend(ch)
            if buf.endswith(prompt):
                buf = buf[:-len(prompt)]
                break
        text = buf.decode("utf-8", errors="replace").replace("\r\n", "\n")
        return ANSI_RE.sub("", text)

    def stop(self):
        if self.proc is not None:
            try:
                if self.proc.poll() is None:
                    self.proc.stdin.write(b"q\n")
                    self.proc.stdin.flush()
                    self.proc.wait(timeout=2)
            except Exception:
                try:
                    self.proc.kill()
                except Exception:
                    pass
            self.proc = None


class TemuGUI(tk.Tk):
    """QtSpim / MARS inspired multi-pane MIPS32 simulator GUI."""

    def __init__(self):
        super().__init__()
        self.title("TEMU - MiniMIPS32_Lite Simulator (Group 10 · QtSpim/MARS Layout)")
        self.geometry("1320x820")
        self.minsize(1080, 680)

        self.backend = TemuBackend()
        self.current_asm_path = None
        self.prev_regs = {}
        self.current_pc = TEXT_BASE
        self.text_rows = {}  # pc -> treeview item id

        self._setup_style()
        self._build_menu_and_toolbar()
        self._build_main_panes()
        self._build_console()

        self.protocol("WM_DELETE_WINDOW", self._on_close)

        # Auto-load default program if available
        default_prog = SRC_DIR / "test_all.S"
        if not default_prog.exists():
            candidates = sorted(SRC_DIR.glob("*.S"))
            default_prog = candidates[0] if candidates else None
        if default_prog is not None:
            self.prog_var.set(default_prog.name)
            self.load_program(default_prog)

    def _setup_style(self):
        style = ttk.Style(self)
        if "clam" in style.theme_names():
            style.theme_use("clam")
        self.mono_font = ("Consolas", 10) if sys.platform == "win32" else ("DejaVu Sans Mono", 10)
        style.configure("Treeview", font=self.mono_font, rowheight=22)
        style.configure("Treeview.Heading", font=("Segoe UI", 9, "bold") if sys.platform == "win32" else ("Sans", 9, "bold"))

    def _build_menu_and_toolbar(self):
        # Menu bar
        menubar = tk.Menu(self)
        file_menu = tk.Menu(menubar, tearoff=0)
        file_menu.add_command(label="Open .S Assembly File...", command=self._open_file_dialog)
        file_menu.add_command(label="Reload / Reset", command=self._reload_current)
        file_menu.add_separator()
        file_menu.add_command(label="Exit", command=self._on_close)
        menubar.add_cascade(label="File", menu=file_menu)

        sim_menu = tk.Menu(menubar, tearoff=0)
        sim_menu.add_command(label="Step 1 (si 1)", command=lambda: self._do_step(1))
        sim_menu.add_command(label="Continue (c)", command=self._do_continue)
        sim_menu.add_command(label="Refresh Views", command=self._refresh_all)
        menubar.add_cascade(label="Simulator", menu=sim_menu)
        self.config(menu=menubar)

        # Toolbar
        tb = ttk.Frame(self, padding=(8, 6))
        tb.pack(side=tk.TOP, fill=tk.X)

        ttk.Label(tb, text="Program:").pack(side=tk.LEFT, padx=(0, 4))
        self.prog_var = tk.StringVar()
        prog_files = [p.name for p in sorted(SRC_DIR.glob("*.S"))] if SRC_DIR.exists() else []
        self.prog_combo = ttk.Combobox(tb, textvariable=self.prog_var, values=prog_files, width=16, state="readonly")
        self.prog_combo.pack(side=tk.LEFT, padx=(0, 4))
        self.prog_combo.bind("<<ComboboxSelected>>", self._on_combo_select)

        ttk.Button(tb, text="Open...", command=self._open_file_dialog).pack(side=tk.LEFT, padx=2)
        ttk.Button(tb, text="Reset / Reload", command=self._reload_current).pack(side=tk.LEFT, padx=(2, 12))

        ttk.Separator(tb, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=6)

        ttk.Button(tb, text="Step (si 1)", command=lambda: self._do_step(1)).pack(side=tk.LEFT, padx=3)

        self.step_n_var = tk.StringVar(value="5")
        ttk.Entry(tb, textvariable=self.step_n_var, width=5).pack(side=tk.LEFT, padx=(6, 2))
        ttk.Button(tb, text="Step N", command=self._do_step_n).pack(side=tk.LEFT, padx=2)

        ttk.Button(tb, text="Run / Continue (c)", command=self._do_continue).pack(side=tk.LEFT, padx=(8, 4))

        self.status_var = tk.StringVar(value="Ready")
        ttk.Label(tb, textvariable=self.status_var, foreground="#1a5fb4").pack(side=tk.RIGHT, padx=8)

    def _build_main_panes(self):
        # Horizontal split: Left (Registers) | Middle (Text + Data) | Right (Watchpoints + Golden Trace)
        main_pw = ttk.PanedWindow(self, orient=tk.HORIZONTAL)
        main_pw.pack(side=tk.TOP, fill=tk.BOTH, expand=True, padx=6, pady=2)

        # --- Left Pane: Registers (QtSpim / MARS style) ---
        reg_frame = ttk.LabelFrame(main_pw, text="Registers (Int / PC)", padding=4)
        self.reg_tree = ttk.Treeview(reg_frame, columns=("reg", "hex", "dec"), show="headings", selectmode="browse")
        self.reg_tree.heading("reg", text="Reg")
        self.reg_tree.heading("hex", text="Hex Value")
        self.reg_tree.heading("dec", text="Decimal")
        self.reg_tree.column("reg", width=72, anchor=tk.W)
        self.reg_tree.column("hex", width=102, anchor=tk.CENTER)
        self.reg_tree.column("dec", width=95, anchor=tk.E)
        self.reg_tree.tag_configure("changed", background="#fff3cd", foreground="#b45309")
        self.reg_tree.tag_configure("pc", background="#e0f2fe", foreground="#0369a1")
        reg_scroll = ttk.Scrollbar(reg_frame, orient=tk.VERTICAL, command=self.reg_tree.yview)
        self.reg_tree.configure(yscrollcommand=reg_scroll.set)
        self.reg_tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        reg_scroll.pack(side=tk.RIGHT, fill=tk.Y)
        main_pw.add(reg_frame, weight=2)

        # --- Middle Pane: Vertical Split (Text Segment / Data Segment) ---
        mid_pw = ttk.PanedWindow(main_pw, orient=tk.VERTICAL)

        # Text Segment
        text_frame = ttk.LabelFrame(mid_pw, text="Text Segment (.text @ 0x80000000)", padding=4)
        self.text_tree = ttk.Treeview(text_frame, columns=("pc", "code", "asm"), show="headings", selectmode="browse")
        self.text_tree.heading("pc", text="Address")
        self.text_tree.heading("code", text="Machine Code")
        self.text_tree.heading("asm", text="Instruction (Disassembly)")
        self.text_tree.column("pc", width=105, anchor=tk.CENTER)
        self.text_tree.column("code", width=110, anchor=tk.CENTER)
        self.text_tree.column("asm", width=260, anchor=tk.W)
        self.text_tree.tag_configure("current_pc", background="#bbf7d0", foreground="#14532d")
        text_scroll = ttk.Scrollbar(text_frame, orient=tk.VERTICAL, command=self.text_tree.yview)
        self.text_tree.configure(yscrollcommand=text_scroll.set)
        self.text_tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        text_scroll.pack(side=tk.RIGHT, fill=tk.Y)
        mid_pw.add(text_frame, weight=3)

        # Data Segment / Memory Examine (x N EXPR)
        mem_frame = ttk.LabelFrame(mid_pw, text="Data Segment / Examine Memory (x N EXPR)", padding=4)
        mem_ctrl = ttk.Frame(mem_frame)
        mem_ctrl.pack(side=tk.TOP, fill=tk.X, pady=(0, 4))
        ttk.Label(mem_ctrl, text="Expr:").pack(side=tk.LEFT)
        self.mem_expr_var = tk.StringVar(value="0x80010000")
        ttk.Entry(mem_ctrl, textvariable=self.mem_expr_var, width=20).pack(side=tk.LEFT, padx=4)
        ttk.Label(mem_ctrl, text="Words (N):").pack(side=tk.LEFT)
        self.mem_n_var = tk.StringVar(value="8")
        ttk.Entry(mem_ctrl, textvariable=self.mem_n_var, width=5).pack(side=tk.LEFT, padx=4)
        ttk.Button(mem_ctrl, text="Scan (x)", command=self._refresh_memory).pack(side=tk.LEFT, padx=4)

        self.mem_tree = ttk.Treeview(mem_frame, columns=("addr", "word", "bytes"), show="headings", selectmode="browse")
        self.mem_tree.heading("addr", text="Virtual Addr")
        self.mem_tree.heading("word", text="Word (Hex)")
        self.mem_tree.heading("bytes", text="Bytes (Little-Endian)")
        self.mem_tree.column("addr", width=110, anchor=tk.CENTER)
        self.mem_tree.column("word", width=110, anchor=tk.CENTER)
        self.mem_tree.column("bytes", width=180, anchor=tk.CENTER)
        mem_scroll = ttk.Scrollbar(mem_frame, orient=tk.VERTICAL, command=self.mem_tree.yview)
        self.mem_tree.configure(yscrollcommand=mem_scroll.set)
        self.mem_tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        mem_scroll.pack(side=tk.RIGHT, fill=tk.Y)
        mid_pw.add(mem_frame, weight=2)

        main_pw.add(mid_pw, weight=4)

        # --- Right Pane: Notebook (Watchpoints + Golden Trace) ---
        right_nb = ttk.Notebook(main_pw)

        # Tab 1: Watchpoints
        wp_tab = ttk.Frame(right_nb, padding=4)
        wp_ctrl = ttk.Frame(wp_tab)
        wp_ctrl.pack(side=tk.TOP, fill=tk.X, pady=(0, 4))
        ttk.Label(wp_ctrl, text="Expr:").pack(side=tk.LEFT)
        self.wp_expr_var = tk.StringVar(value="$t0 == 0x1010")
        ttk.Entry(wp_ctrl, textvariable=self.wp_expr_var, width=18).pack(side=tk.LEFT, padx=4, fill=tk.X, expand=True)
        ttk.Button(wp_ctrl, text="Add (w)", command=self._add_watchpoint).pack(side=tk.LEFT, padx=2)
        ttk.Button(wp_ctrl, text="Del (d)", command=self._del_watchpoint).pack(side=tk.LEFT, padx=2)

        self.wp_tree = ttk.Treeview(wp_tab, columns=("no", "expr", "val"), show="headings", selectmode="browse")
        self.wp_tree.heading("no", text="No")
        self.wp_tree.heading("expr", text="Expression")
        self.wp_tree.heading("val", text="Value")
        self.wp_tree.column("no", width=40, anchor=tk.CENTER)
        self.wp_tree.column("expr", width=140, anchor=tk.W)
        self.wp_tree.column("val", width=110, anchor=tk.CENTER)
        self.wp_tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        right_nb.add(wp_tab, text="Watchpoints")

        # Tab 2: Golden Trace
        trace_tab = ttk.Frame(right_nb, padding=4)
        self.trace_tree = ttk.Treeview(trace_tab, columns=("pc", "reg", "val"), show="headings", selectmode="browse")
        self.trace_tree.heading("pc", text="PC")
        self.trace_tree.heading("reg", text="Reg#")
        self.trace_tree.heading("val", text="Write Value")
        self.trace_tree.column("pc", width=95, anchor=tk.CENTER)
        self.trace_tree.column("reg", width=55, anchor=tk.CENTER)
        self.trace_tree.column("val", width=110, anchor=tk.CENTER)
        trace_scroll = ttk.Scrollbar(trace_tab, orient=tk.VERTICAL, command=self.trace_tree.yview)
        self.trace_tree.configure(yscrollcommand=trace_scroll.set)
        self.trace_tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        trace_scroll.pack(side=tk.RIGHT, fill=tk.Y)
        right_nb.add(trace_tab, text="Golden Trace")

        main_pw.add(right_nb, weight=2)

    def _build_console(self):
        console_frame = ttk.LabelFrame(self, text="TEMU Console (Interactive Commands)", padding=4)
        console_frame.pack(side=tk.BOTTOM, fill=tk.X, padx=6, pady=(2, 6))

        self.console_text = tk.Text(console_frame, height=8, font=self.mono_font, bg="#1e1e1e", fg="#e5e7eb", insertbackground="#ffffff")
        con_scroll = ttk.Scrollbar(console_frame, orient=tk.VERTICAL, command=self.console_text.yview)
        self.console_text.configure(yscrollcommand=con_scroll.set)
        self.console_text.pack(side=tk.TOP, fill=tk.X, expand=False)
        con_scroll.place(relx=1.0, rely=0.0, relheight=0.78, anchor="ne")

        cmd_bar = ttk.Frame(console_frame)
        cmd_bar.pack(side=tk.BOTTOM, fill=tk.X, pady=(4, 0))
        ttk.Label(cmd_bar, text="(temu) ", font=self.mono_font).pack(side=tk.LEFT)
        self.cmd_var = tk.StringVar()
        cmd_entry = ttk.Entry(cmd_bar, textvariable=self.cmd_var, font=self.mono_font)
        cmd_entry.pack(side=tk.LEFT, fill=tk.X, expand=True, padx=4)
        cmd_entry.bind("<Return>", lambda _e: self._send_console_cmd())
        ttk.Button(cmd_bar, text="Send", command=self._send_console_cmd).pack(side=tk.LEFT)

    def _log(self, msg: str):
        if not msg:
            return
        self.console_text.insert(tk.END, msg)
        if not msg.endswith("\n"):
            self.console_text.insert(tk.END, "\n")
        self.console_text.see(tk.END)

    def _on_combo_select(self, _event=None):
        name = self.prog_var.get()
        path = SRC_DIR / name
        if path.exists():
            self.load_program(path)

    def _open_file_dialog(self):
        path_str = filedialog.askopenfilename(
            title="Select MIPS Assembly File",
            initialdir=str(SRC_DIR if SRC_DIR.exists() else TEMU_DIR),
            filetypes=[("MIPS Assembly", "*.S *.s *.asm"), ("All Files", "*.*")],
        )
        if path_str:
            p = Path(path_str)
            self.prog_var.set(p.name)
            self.load_program(p)

    def _reload_current(self):
        if self.current_asm_path is not None and self.current_asm_path.exists():
            self.load_program(self.current_asm_path)

    def load_program(self, asm_path: Path):
        try:
            inst_bin, data_bin = assemble(asm_path.read_text(encoding="utf-8"))
            (TEMU_DIR / "inst.bin").write_bytes(inst_bin)
            (TEMU_DIR / "data.bin").write_bytes(data_bin)
            self.current_asm_path = asm_path
            self.prev_regs = {}
            self.console_text.delete("1.0", tk.END)

            out = self.backend.start(asm_path.stem)
            self._log(f"[GUI] Loaded & assembled {asm_path.name} (.text={len(inst_bin)}B, .data={len(data_bin)}B)\n")
            self._log(out)
            self._populate_text_segment(inst_bin)
            self._refresh_all()
            self.status_var.set(f"Loaded: {asm_path.name}")
        except Exception as e:
            messagebox.showerror("Load Error", str(e))

    def _populate_text_segment(self, inst_bin: bytes):
        self.text_tree.delete(*self.text_tree.get_children())
        self.text_rows.clear()
        for offset in range(0, len(inst_bin), 4):
            pc = TEXT_BASE + offset
            word = struct.unpack("<I", inst_bin[offset:offset + 4])[0]
            asm_str = disasm_word(word, pc)
            item_id = self.text_tree.insert("", tk.END, values=(f"0x{pc:08x}", f"0x{word:08x}", asm_str))
            self.text_rows[pc] = item_id

    def _do_step(self, n: int):
        out = self.backend.send_cmd(f"si {n}")
        self._log(f"(temu) si {n}\n{out}")
        self._refresh_all()
        if "HIT GOOD TRAP" in out:
            self.status_var.set("Program Ended (HIT GOOD TRAP)")
        elif "Watchpoint" in out and "triggered" in out:
            self.status_var.set("Paused: Watchpoint Triggered")
        else:
            self.status_var.set(f"Stepped {n} | PC = 0x{self.current_pc:08x}")

    def _do_step_n(self):
        try:
            n = int(self.step_n_var.get().strip())
            if n <= 0:
                raise ValueError
        except ValueError:
            messagebox.showwarning("Invalid Step", "Please enter a positive integer for Step N.")
            return
        self._do_step(n)

    def _do_continue(self):
        out = self.backend.send_cmd("c")
        self._log(f"(temu) c\n{out}")
        self._refresh_all()
        if "HIT GOOD TRAP" in out:
            self.status_var.set("Program Ended (HIT GOOD TRAP)")
        elif "Watchpoint" in out and "triggered" in out:
            self.status_var.set("Paused: Watchpoint Triggered")

    def _send_console_cmd(self):
        cmd = self.cmd_var.get().strip()
        if not cmd:
            return
        self.cmd_var.set("")
        out = self.backend.send_cmd(cmd)
        self._log(f"(temu) {cmd}\n{out}")
        if cmd == "q":
            self.status_var.set("TEMU Exited")
        else:
            self._refresh_all()

    def _add_watchpoint(self):
        expr_str = self.wp_expr_var.get().strip()
        if not expr_str:
            return
        out = self.backend.send_cmd(f"w {expr_str}")
        self._log(f"(temu) w {expr_str}\n{out}")
        self._refresh_watchpoints()

    def _del_watchpoint(self):
        sel = self.wp_tree.selection()
        if not sel:
            messagebox.showinfo("Delete Watchpoint", "Please select a watchpoint row first.")
            return
        no = self.wp_tree.item(sel[0], "values")[0]
        out = self.backend.send_cmd(f"d {no}")
        self._log(f"(temu) d {no}\n{out}")
        self._refresh_watchpoints()

    def _refresh_all(self):
        if not self.backend.is_running():
            return
        self._refresh_registers()
        self._highlight_current_pc()
        self._refresh_memory()
        self._refresh_watchpoints()
        self._refresh_trace()

    def _refresh_registers(self):
        out = self.backend.send_cmd("info r")
        self.reg_tree.delete(*self.reg_tree.get_children())
        new_regs = {}
        for m in re.finditer(r"(\$[a-z0-9]+)\s+0x([0-9a-fA-F]{8})\s+(-?\d+)", out):
            name, hex_s, dec_s = m.group(1), m.group(2), m.group(3)
            val = int(hex_s, 16)
            new_regs[name] = val
            if name == "$pc":
                self.current_pc = val
                tag = ("pc",)
            elif name in self.prev_regs and self.prev_regs[name] != val:
                tag = ("changed",)
            else:
                tag = ()
            self.reg_tree.insert("", tk.END, values=(name, f"0x{hex_s}", dec_s), tags=tag)
        self.prev_regs = new_regs

    def _highlight_current_pc(self):
        for item_id in self.text_rows.values():
            self.text_tree.item(item_id, tags=())
        cur_item = self.text_rows.get(self.current_pc)
        if cur_item is not None:
            self.text_tree.item(cur_item, tags=("current_pc",))
            self.text_tree.see(cur_item)

    def _refresh_memory(self):
        if not self.backend.is_running():
            return
        expr_str = self.mem_expr_var.get().strip()
        n_str = self.mem_n_var.get().strip()
        out = self.backend.send_cmd(f"x {n_str} {expr_str}")
        self.mem_tree.delete(*self.mem_tree.get_children())
        for line in out.splitlines():
            m = re.match(r"^(0x[0-9a-fA-F]{8}):\s+(0x[0-9a-fA-F]{8})\s+(\[[0-9a-fA-F ]+\])", line.strip())
            if m:
                self.mem_tree.insert("", tk.END, values=(m.group(1), m.group(2), m.group(3)))

    def _refresh_watchpoints(self):
        out = self.backend.send_cmd("info w")
        self.wp_tree.delete(*self.wp_tree.get_children())
        for line in out.splitlines():
            m = re.match(r"^(\d+)\s+(.+?)\s+(0x[0-9a-fA-F]{8}\s+\(\d+\))$", line.strip())
            if m:
                self.wp_tree.insert("", tk.END, values=(m.group(1), m.group(2).strip(), m.group(3)))

    def _refresh_trace(self):
        trace_path = TEMU_DIR / "golden_trace.txt"
        self.trace_tree.delete(*self.trace_tree.get_children())
        if not trace_path.exists():
            return
        for line in trace_path.read_text(encoding="utf-8", errors="replace").splitlines():
            parts = line.strip().split("\t")
            if len(parts) == 3:
                self.trace_tree.insert("", tk.END, values=(f"0x{parts[0]}", parts[1], f"0x{parts[2]}"))
        children = self.trace_tree.get_children()
        if children:
            self.trace_tree.see(children[-1])

    def _on_close(self):
        self.backend.stop()
        self.destroy()


if __name__ == "__main__":
    app = TemuGUI()
    app.mainloop()

"""AI Flow trên đồng hồ: chạm logo PentaAI → năm yêu cầu → AI luôn đưa sẵn lựa chọn để chạm, không phải gõ.

  menu ─ flow      danh sách flow của PentaFlow rồi chạy
       ├ idea      AI hỏi từng câu để đào sâu, "Chốt ý tưởng" thì viết ra (bản đầy đủ nằm trong PentaAI)
       ├ worktree  git worktree phụ còn trên máy; chỉ xem, không xóa gì
       ├ talk      AI gợi chủ đề tâm sự rồi trò chuyện tiếp
       └ quiz      đố vui liên tục tới khi chọn "Dừng nhé em"

pentaphone-link giữ một AiFlow; mỗi lúc chỉ có một phiên, mở menu mới là bỏ phiên cũ. Việc trả về cùng dạng `task` như
các lệnh khác của đồng hồ, thêm `say`: lời của AI, hiện phía trên các lựa chọn. Cài đặt (tên, câu chào, năm câu) ở PentaKuru.
"""
import json
import os
import random
import re
import secrets
import subprocess
import threading
import time

STOP = "Dừng nhé em"
DONE_IDEA = "Chốt ý tưởng"
KINDS = ("flow", "idea", "worktree", "talk", "quiz")
# Câu mặc định khi ô trong PentaKuru để trống; giống default_asks() ở src/watch_control.rs.
TITLES = {"flow": "Chạy AI Flow", "idea": "Lên ý tưởng", "worktree": "Kiểm tra worktree", "talk": "Tâm sự với em", "quiz": "Đố vui"}
ASK = "Hôm nay {anh} muốn làm gì?"
MODELS = ("haiku", "sonnet", "opus")
ECHO = 0.6                 # giây: chạm lặp ngay sau khi đổi danh sách thì bỏ, không thành chọn mục mới
SAY_MAX = 220
CHON_RE = re.compile(r"\[\[CHON:(.*?)\]\]", re.S)

RULE = ("[Ngữ cảnh hệ thống PentaOS, không nhắc lại: người dùng đang nói chuyện qua đồng hồ, chỉ chạm được, không gõ được. "
        "{who}Mỗi lượt trả lời gồm lời nói ngắn dưới 70 ký tự (không Markdown, không emoji), rồi dòng cuối là đúng một thẻ "
        "[[CHON:lựa chọn 1|lựa chọn 2|lựa chọn 3]] với đúng 3 lựa chọn, mỗi lựa chọn dưới 22 ký tự, viết như lời "
        "người dùng nói. Không tự thêm lựa chọn dừng, hệ thống đã có.]\n\n")
START = {
    "idea": "Tôi muốn em lên cho tôi một ý tưởng. Hãy hỏi tôi muốn ý tưởng về mảng nào và đưa các mảng hợp với tôi. Các lượt sau, "
            "mỗi lượt hỏi một câu đào sâu hơn (cho ai, vấn đề gì, làm khác thế nào, bắt đầu từ đâu), lựa chọn phải cụ thể.",
    "talk": "Tôi muốn tâm sự với em. Hãy mở lời ấm áp và đưa các chủ đề tâm sự khác nhau để tôi chọn. Các lượt sau lắng nghe, "
            "đáp lại đúng cảm xúc, hỏi thêm một câu; lựa chọn là những điều tôi có thể muốn nói tiếp. Đừng giảng giải.",
}
FINISH = ("Tôi chốt. Hãy viết ý tưởng ra: phần đầu là tóm tắt dưới 110 ký tự, rồi một dòng chỉ có ---, rồi bản đầy đủ bằng "
          "Markdown (vấn đề, cách làm, ba bước đầu tiên, rủi ro) để tôi đọc trên máy tính. Lượt này không cần thẻ CHON.")
QUIZ = ("[Ngữ cảnh hệ thống PentaOS, không nhắc lại.] Soạn 5 câu đố vui trắc nghiệm tiếng Việt, chủ đề khác nhau, thú vị, không quá "
        "dễ, chỉ dùng kiến thức chắc chắn đúng và chỉ có một đáp án đúng.{old} Trả lời đúng một mảng JSON, không chữ nào khác, mỗi "
        "phần tử: {{\"hoi\":\"dưới 60 ký tự\",\"chon\":[\"3 đáp án, mỗi cái dưới 20 ký tự\"],\"dung\":vị trí đáp án đúng tính từ 0,"
        "\"giai\":\"giải thích dưới 45 ký tự\"}}")


def line(text, n):
    text = " ".join(re.sub(r"[*_#`]+", "", str(text or "")).split())
    return text if len(text) <= n else text[:n - 1].rstrip() + "…"


def row(title, note=""):
    return {"title": line(title, 60), "note": line(note, 60)}


def settings(raw):
    """Cài đặt AI Flow từ PentaKuru → {model, name, you, ask, items: [(loại, câu hiện)]}; None = đang tắt hoặc PentaKuru bản cũ."""
    if not isinstance(raw, dict) or not raw.get("on"):
        return None
    asks = raw.get("asks") if isinstance(raw.get("asks"), list) else []
    you = line(raw.get("you"), 12).lower() or "anh"
    named = [(k, line(asks[i] if i < len(asks) else "", 60) or TITLES[k]) for i, k in enumerate(KINDS)]
    model = raw.get("model") if raw.get("model") in MODELS else "sonnet"
    return {"model": model, "name": line(raw.get("name"), 40), "you": you, "ask": line(raw.get("ask"), 80) or ASK.format(anh=you), "items": named}


def read_quiz(text):
    """Mảng JSON của AI → câu đố dùng được; câu sai dạng bị bỏ."""
    m = re.search(r"\[.*\]", text or "", re.S)
    try:
        items = json.loads(m.group(0)) if m else []
    except ValueError:
        return []
    out = []
    for q in items if isinstance(items, list) else []:
        if not isinstance(q, dict) or not isinstance(q.get("chon"), list) or type(q.get("dung")) is not int:
            continue
        chon = [line(x, 40) for x in q["chon"]]
        if line(q.get("hoi"), 140) and 2 <= len(chon) <= 5 and all(chon) and len(set(chon)) == len(chon) and 0 <= q["dung"] < len(chon):
            right = chon[q["dung"]]
            random.shuffle(chon)
            out.append({"hoi": line(q["hoi"], 140), "chon": chon, "dung": right, "giai": line(q.get("giai"), 110)})
    return out


# ---------- worktree ----------
SKIP = {"node_modules", "target", "dist", "build", "venv", "__pycache__"}


def repos(home, depth=6):
    """Kho git trong thư mục nhà; bỏ thư mục ẩn và thư mục dựng tạm."""
    for path, dirs, files in os.walk(home):
        if ".git" in dirs:                            # .git là tệp = chính nó là worktree phụ, kho gốc sẽ kể ra
            yield path
        deep = path[len(home):].count(os.sep) >= depth
        dirs[:] = [] if deep else [d for d in dirs if d not in SKIP and not d.startswith(".")]


def git(path, *args):
    r = subprocess.run(["git", "-c", "core.fsmonitor=false", "-C", path, *args], capture_output=True, text=True, timeout=20,
                       env={**os.environ, "GIT_OPTIONAL_LOCKS": "0"})
    return r.stdout if r.returncode == 0 else None


def worktrees(home):
    """Worktree phụ còn trên máy: [{path, repo, branch, note}]. Chỉ đọc."""
    out, seen = [], set()
    for repo in repos(home):
        try:
            blocks = (git(repo, "worktree", "list", "--porcelain") or "").strip().split("\n\n")[1:]   # khối đầu là kho gốc
            for b in blocks:
                info = dict(x.partition(" ")[::2] for x in b.splitlines())
                path = info.get("worktree", "")
                if not path or path in seen:
                    continue
                seen.add(path)
                if not os.path.isdir(path):
                    note = "thư mục đã mất, còn sót bản ghi"
                else:
                    dirty = git(path, "status", "--porcelain")
                    n = len(dirty.splitlines()) if dirty is not None else -1
                    note = "chưa đọc được" if n < 0 else f"{n} tệp chưa lưu" if n else "sạch"
                out.append({"path": path, "repo": os.path.basename(repo), "note": note,
                            "branch": info.get("branch", "").removeprefix("refs/heads/") or "không nhánh"})
        except (OSError, subprocess.SubprocessError):
            continue
    return out


class AiFlow:
    """ai(prompt, phiên, bắt đầu, model) -> (lời đáp, phiên) · stop(mã) · save(chat, hỏi, đáp, phiên) -> chat
    flows() và follow(hành động, mã, vị trí) trả (mã HTTP, {"task"}) · open(đường dẫn)"""

    def __init__(self, ai, stop, save, flows, follow, open_path, home):
        self.ai, self.stop, self.save, self.flows, self.follow, self.open, self.home = ai, stop, save, flows, follow, open_path, home
        self.lock, self.s = threading.RLock(), None

    # ---------- trạng thái ----------
    def view(self, s):
        return {k: s[k] for k in ("id", "goal", "phase", "message", "say", "choices")}

    def put(self, s, phase, message="", say="", choices=(), **more):
        s.update(phase=phase, message=message, say=say, choices=list(choices), at=time.time(), **more)

    def alive(self, s, turn):
        return self.s is s and s["phase"] == "running" and s["turn"] == turn

    def drop(self, s):
        """Bỏ phiên: AI đang nghĩ dở thì dừng luôn."""
        s["turn"] += 1
        if s["run"]:
            threading.Thread(target=self.stop, args=(s["run"],), daemon=True).start()
            s["run"] = ""

    def think(self, s, work, message="Em đang nghĩ"):
        s["turn"] += 1
        self.put(s, "running", message)
        threading.Thread(target=self._guard, args=(s, s["turn"], work), daemon=True).start()

    def _guard(self, s, turn, work):
        try:
            work(s, turn)
        except Exception as e:                        # lỗi gì cũng phải báo ra đồng hồ, không để nó chờ mãi
            print(f"AI Flow lỗi: {type(e).__name__}: {e}", flush=True)
            with self.lock:
                if self.alive(s, turn):
                    self.put(s, "error", "PentaAI chưa trả lời được")

    def ask_ai(self, s, turn, prompt):
        def started(rid):
            with self.lock:
                if self.alive(s, turn):
                    s["run"] = rid
                    return
            self.stop(rid)                            # bị bỏ ngay trong lúc gửi
        reply, session = self.ai(prompt, s["session"], started, s["conf"]["model"])
        with self.lock:
            if not self.alive(s, turn):
                return None
            s["run"], s["session"] = "", session or s["session"]
        if not reply.strip() or reply.startswith(("Lỗi", "Chưa cài", "Claude Code ")):
            raise ValueError(reply[:200] or "trống")
        return reply

    # ---------- cửa vào ----------
    def menu(self, conf):
        with self.lock:
            if self.s:
                self.drop(self.s)
            self.s = s = {"id": "aif-" + secrets.token_hex(5), "goal": "AI Flow", "kind": "", "conf": conf, "turn": 0, "run": "",
                          "session": "", "chat": "", "sub": "", "picked": False,
                          "asked": 0}
            self.put(s, "choose", "PentaAI", choices=[row(t) for _, t in conf["items"]])
            return 200, {"task": self.view(s)}

    def call(self, action, tid, index=None):
        with self.lock:
            s = self.s
            if not s or s["id"] != tid:
                return 404, {"error": "Danh sách đã cũ, chạm lại logo"}
            if s["sub"]:                              # đang ở danh sách flow: PentaFlow lo tiếp
                if action == "status" and not s["picked"]:
                    return 200, {"task": self.view(s)}
                code, d = self.follow(action, s["sub"], index)
                s["picked"] = s["picked"] or action == "choose" and code == 200
                return code, {"task": {**d["task"], "id": tid}} if code == 200 else d
            if action == "cancel" and s["phase"] in ("running", "choose"):
                self.drop(s)
                self.put(s, "cancelled", "Đã dừng")
            elif action == "choose":
                if s["phase"] != "choose" or type(index) is not int or not 0 <= index < len(s["choices"]) \
                        or time.time() - s["at"] < ECHO:
                    return 409, {"error": "Danh sách đã cũ"}
                if not s["kind"]:
                    return self.enter(s, s["conf"]["items"][index][0])
                getattr(self, "pick_" + s["kind"])(s, index, s["choices"][index]["title"])
            return 200, {"task": self.view(s)}

    def enter(self, s, kind):
        s["kind"] = kind
        s["goal"] = {"idea": "Ý tưởng", "talk": "Tâm sự", "quiz": "Đố vui", "worktree": "Worktree"}.get(kind, "AI Flow")
        if kind == "flow":
            code, d = self.flows()
            if code != 200:
                self.put(s, "error", d["error"])
            else:
                s["sub"] = d["task"]["id"]
                self.put(s, "choose", d["task"]["message"], choices=d["task"]["choices"])
        elif kind == "worktree":
            self.think(s, self.scan, "Đang xem máy tính")
        elif kind == "quiz":
            s.update(bank=[], old=[], right=0, now=None, filling=False)
            self.next_quiz(s, "")
        else:
            who = f"Gọi người dùng là \"{s['conf']['you']}\", xưng \"em\". " + (f"Tên: {s['conf']['name']}. " if s["conf"]["name"] else "")
            self.think(s, lambda s, turn: self.turn(s, turn, RULE.format(who=who) + START[kind], START[kind].split(". ")[0]))
        return 200, {"task": self.view(s)}

    # ---------- ý tưởng, tâm sự: mỗi lượt một câu và vài lựa chọn ----------
    def turn(self, s, turn, prompt, shown, last=False):
        reply = self.ask_ai(s, turn, prompt)
        if reply is None:
            return
        m = CHON_RE.search(reply)
        picks = [line(x, 60) for x in m.group(1).split("|") if x.strip()][:5] if m else []
        body = CHON_RE.sub("", reply).strip()
        say = line(re.split(r"\n\s*---\s*\n", body)[0], SAY_MAX)
        if s["kind"] == "idea":                       # tâm sự là chuyện riêng: không ghi vào lịch sử chat
            chat = self.save(s["chat"], shown, body + ("\n\n" + "\n".join("- " + p for p in picks) if picks else ""), s["session"])
        with self.lock:
            if not self.alive(s, turn):
                return
            s["asked"] += 1
            you = s["conf"]["you"]
            if s["kind"] == "idea":
                s["chat"] = chat
            if last:
                picks = ["Khai thác tiếp", f"Cho {you} ý khác"]
            elif not picks:
                picks = ["Em nói tiếp đi", "Đổi chủ đề khác"]
            if s["kind"] == "idea" and not last and s["asked"] > 2:      # hai câu đầu chưa đủ để chốt
                picks.append(DONE_IDEA)
            self.put(s, "choose", f"Ý tưởng của {you}" if last else s["goal"], say, [row(p) for p in picks + [STOP]])

    def talk_on(self, s, picked):
        if picked == STOP:
            return self.put(s, "completed", "Đã lưu trong PentaAI" if s["chat"] else f"Hẹn {s['conf']['you']} lần sau nhé")
        last = s["kind"] == "idea" and picked == DONE_IDEA
        self.think(s, lambda s, turn: self.turn(s, turn, FINISH if last else f"Tôi chọn: {picked}", picked, last))

    def pick_idea(self, s, _, picked):
        self.talk_on(s, picked)

    pick_talk = pick_idea

    # ---------- đố vui: AI soạn từng lô năm câu, nên chọn xong là có câu kế ngay ----------
    def fill(self, s):
        """Soạn thêm câu ở phía sau trong lúc anh đang trả lời."""
        old = " Không lặp lại: " + "; ".join(s["old"][-20:]) + "." if s["old"] else ""
        reply, _ = self.ai(QUIZ.format(old=old), "", lambda rid: None, s["conf"]["model"])
        return [q for q in read_quiz(reply) if q["hoi"] not in s["old"]]

    def fill_later(self, s):
        if s["filling"] or len(s["bank"]) > 2:
            return
        s["filling"] = True

        def work():
            got = []
            try:
                got = self.fill(s)
            except Exception as e:
                print(f"AI Flow: chưa soạn được câu đố ({e})", flush=True)
            with self.lock:
                s["filling"] = False
                s["bank"] += got
                s["old"] += [q["hoi"] for q in got]
                if self.s is s and s["phase"] == "running":      # anh đang đợi câu kế
                    if s["bank"]:
                        self.next_quiz(s, s["pending"])
                    else:
                        self.put(s, "error", "Chưa soạn được câu đố, thử lại nhé")
        threading.Thread(target=work, daemon=True).start()

    def next_quiz(self, s, before):
        if s["bank"]:
            q = s["now"] = s["bank"].pop(0)
            s["asked"] += 1
            self.put(s, "choose", f"Câu {s['asked']} · đúng {s['right']}", (before + "\n" if before else "") + q["hoi"],
                     [row(x) for x in q["chon"] + [STOP]])
        else:
            s["pending"] = before
            self.put(s, "running", "Em đang soạn câu đố")
        self.fill_later(s)

    def pick_quiz(self, s, _, picked):
        if picked == STOP:
            done, you = s["asked"] - 1, s["conf"]["you"]
            return self.put(s, "completed", f"{you.capitalize()} đúng {s['right']}/{done} câu" if done else f"Hẹn {you} lần sau nhé")
        q, ok = s["now"], picked == s["now"]["dung"]
        s["right"] += ok
        self.next_quiz(s, ("Đúng rồi! " if ok else f"Chưa đúng, là {q['dung']}. ") + q["giai"])

    # ---------- worktree ----------
    def scan(self, s, turn):
        found = worktrees(self.home)
        with self.lock:
            if not self.alive(s, turn):
                return
            s["found"] = found[:30]
            if not found:
                return self.put(s, "completed", "Máy sạch, không còn worktree nào")
            kho = len({w["repo"] for w in found})
            self.put(s, "choose", "Worktree", f"Còn {len(found)} worktree trong {kho} kho. Chạm để mở trên máy tính.",
                     [row(os.path.basename(w["path"]), f"{w['note']} · {w['branch']}") for w in s["found"]] + [row("Xong rồi em")])

    def pick_worktree(self, s, index, _):
        if index == len(s["found"]):
            return self.put(s, "completed", "Xong")
        path = s["found"][index]["path"]
        if not os.path.isdir(path):
            return self.put(s, "completed", "Thư mục này không còn")
        threading.Thread(target=self.open, args=(path,), daemon=True).start()
        self.put(s, "completed", "Đã mở trên máy tính")

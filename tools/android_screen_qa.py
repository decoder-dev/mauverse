"""Run the offline MAUI Android screens on a booted emulator."""
import json
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE = "com.pmi4freal.mauverse3.qa"
TABS = ("Главная", "Расписание", "Сервисы", "Новости", "Профиль")
SERVICES = (
    ("forms", "Онлайн-формы", "Справки"),
    ("chat-list", "Мессенджер ЭИОС", "Последние диалоги"),
    ("campus", "Навигатор по корпусам", "Навигатор"),
    ("debts", "Учебные задолженности", "Информация из университетской системы"),
    ("digital", "Цифровые сервисы", "Цифровые сервисы"),
    ("student", "Студенту", "Студенту"),
    ("applicant", "Абитуриенту", "Абитуриенту"),
    ("science", "Наука", "Наука"),
    ("international", "International", "International"),
    ("teachers", "Контакты преподавателей", "Контакты преподавателя"),
    ("phones", "Подразделения и телефоны", "Телефоны"),
    ("contacts", "Контакты и реквизиты", "Контакты и реквизиты"),
    ("events", "Календарь событий", "Календарь событий"),
    ("webview", "ЭИОС", "eios.mauniver.ru"),
)


def adb(*args, timeout=22):
    return subprocess.run(["adb", *args], check=True, capture_output=True, timeout=timeout).stdout


def shell(*args):
    return adb("shell", *args)


def bounds(node):
    return tuple(map(int, re.findall(r"\d+", node.get("bounds", ""))))


def dump():
    shell("uiautomator", "dump", "/sdcard/mauverse-window.xml")
    return ET.fromstring(shell("cat", "/sdcard/mauverse-window.xml"))


def choose(root, label, *, bottom=False, contains=False, field=None):
    result = []
    for node in root.iter("node"):
        if field and not node.get("class", "").endswith(field):
            continue
        labels = (node.get("text", "").strip(), node.get("content-desc", "").strip())
        if not any(label in value if contains else value == label or value.startswith(label + ",") for value in labels):
            continue
        rect = bounds(node)
        if len(rect) == 4 and rect[2] > rect[0] and rect[3] > rect[1]:
            result.append(node)
    if result:
        return (max if bottom else min)(result, key=lambda n: bounds(n)[1])


def wait_for(label, *, seconds=25, **kwargs):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        try:
            node = choose(dump(), label, **kwargs)
            if node is not None:
                return node
        except (ET.ParseError, subprocess.SubprocessError):
            pass
        time.sleep(0.3)
    raise RuntimeError(f"Missing on screen: {label}")


def tap(node):
    left, top, right, bottom = bounds(node)
    shell("input", "tap", str((left + right) // 2), str((top + bottom) // 2))
    time.sleep(0.35)


def back():
    shell("input", "keyevent", "4")
    time.sleep(0.4)


def open_tab(label):
    for _ in range(5):
        root = dump()
        matches = [choose(root, tab, bottom=True) for tab in TABS]
        if sum(node is not None for node in matches) >= 3:
            node = choose(root, label, bottom=True)
            if node is not None:
                tap(node)
                return
        back()
    raise RuntimeError(f"Could not return to tab {label}")


def find_scrolling(label):
    for attempt in range(12):
        root = dump()
        node = choose(root, label)
        if node is not None:
            return node
        _, _, width, height = bounds(next(root.iter("node")))
        start, end = (0.72, 0.30) if attempt < 6 else (0.30, 0.72)
        shell("input", "swipe", str(width // 2), str(int(height * start)),
              str(width // 2), str(int(height * end)), "350")
        time.sleep(0.35)
    raise RuntimeError(f"Could not scroll to {label}")


def tap_scrolling(label):
    tap(find_scrolling(label))


def main():
    apk, theme, destination = sys.argv[1:]
    out = Path(destination)
    out.mkdir(parents=True, exist_ok=True)
    results = []

    def evidence(name):
        (out / f"{name}.png").write_bytes(adb("exec-out", "screencap", "-p"))
        try:
            ET.ElementTree(dump()).write(out / f"{name}.xml", encoding="utf-8", xml_declaration=True)
        except (ET.ParseError, subprocess.SubprocessError):
            pass

    def check(name, action):
        try:
            action()
            evidence(name)
            results.append({"screen": name, "passed": True})
            print(f"PASS {name}", flush=True)
        except Exception as error:
            results.append({"screen": name, "passed": False, "error": str(error)})
            print(f"FAIL {name}: {error}", flush=True)
            try:
                evidence(f"{name}-failed")
            except (OSError, subprocess.SubprocessError):
                pass

    def login():
        tap(wait_for("Логин учебного портала", field="EditText"))
        shell("input", "text", "qa-student")
        # The keyboard can hide the password field on a short screen.
        back()
        tap(wait_for("Пароль учебного портала", field="EditText"))
        shell("input", "text", "offline-fixture")
        back()
        tap(wait_for("Войти"))
        tap(wait_for("ПГ 1", seconds=40))
        wait_for("Быстрый доступ", seconds=40)

    def tab(label, marker):
        open_tab(label)
        wait_for(marker)

    def service(label, marker, detail=None):
        open_tab("Сервисы")
        tap_scrolling(label)
        wait_for(marker, contains=marker == "eios.mauniver.ru")
        if detail:
            tap_scrolling(detail[0])
            wait_for(detail[1])

    def whole_group_schedule():
        tab("Расписание", "Две недели занятий и личные заметки")
        tap(wait_for("Показать"))
        tap(wait_for("Вся группа"))
        tap(wait_for("Скрыть"))
        find_scrolling("Лабораторная QA 1")
        find_scrolling("Лабораторная QA 2")
        tap_scrolling("Показать")
        tap(wait_for("ПГ 1"))
        tap(wait_for("Скрыть"))
        find_scrolling("Лабораторная QA 1")

    def schedule_note():
        tab("Расписание", "Две недели занятий и личные заметки")
        tap_scrolling("Действия с занятием")
        tap(wait_for("Создать заметку"))
        wait_for("Название заметки")

    def news_detail():
        tab("Новости", "События и объявления университета")
        tap_scrolling("Тестовая новость QA")
        wait_for("Материал для проверки карточки и подробностей.", contains=True)

    def news_retry():
        tab("Новости", "События и объявления университета")
        tap(wait_for("Информация"))
        wait_for("Не удалось загрузить новости")
        tap(wait_for("Повторить загрузку"))
        wait_for("Объявление QA")

    def settings():
        tab("Профиль", "Учетная запись и учебные данные")
        tap_scrolling("Настройки приложения")
        wait_for("Тема приложения")

    try:
        adb("install", apk, timeout=120)
        shell("cmd", "uimode", "night", "yes" if theme == "dark" else "no")
        adb("logcat", "-c")
        shell("monkey", "-p", PACKAGE, "-c", "android.intent.category.LAUNCHER", "1")
        check("login", lambda: wait_for("Вход в университетские сервисы", seconds=50))
        check("home", login)
        if results[-1]["passed"]:
            check("schedule", lambda: tab("Расписание", "Две недели занятий и личные заметки"))
            check("schedule-whole-group", whole_group_schedule)
            check("schedule-note", schedule_note)
            check("services", lambda: tab("Сервисы", "Учебные сервисы и разделы сайта МАУ"))
            check("news", lambda: tab("Новости", "События и объявления университета"))
            check("news-detail", news_detail)
            check("news-filter-retry", news_retry)
            check("profile", lambda: tab("Профиль", "Учетная запись и учебные данные"))
            check("settings", settings)
            for name, label, marker in SERVICES:
                check(name, lambda label=label, marker=marker: service(label, marker))
            check("certificate", lambda: service("Онлайн-формы", "Справки",
                                                  ("Справка об обучении", "Заказ справки")))
    finally:
        (out / "results.json").write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
        (out / "logcat.txt").write_bytes(adb("logcat", "-d", timeout=35))

    if not results or not all(result["passed"] for result in results):
        return 1
    crash_log = (out / "logcat.txt").read_text(encoding="utf-8", errors="replace")
    if re.search(r"(FATAL EXCEPTION[^\n]*\n[^\n]*Process: |ANR in )" + re.escape(PACKAGE), crash_log):
        print("App crash or ANR found in logcat", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

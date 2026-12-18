#!/usr/bin/env python3
"""Generate standalone checker thresholds and the README resource table."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REQUIREMENTS = json.loads((ROOT / "requirements.json").read_text(encoding="utf-8"))


def triple(prefix, values):
    return "; ".join(f"{prefix}_{key}={value}" for key, value in zip(("CORES", "MEM", "DISK"), values))


def shell_thresholds():
    r = REQUIREMENTS
    return "\n".join([
        triple("MIN", r["combined"]["minimum"]),
        triple("MID", r["combined"]["medium"]),
        triple("FUL", r["combined"]["reserve"]),
        triple("SVC_MIN", r["services"]["minimum"]),
        triple("SVC_MID", r["services"]["medium"]),
        triple("VIS", r["vision_addition"]),
        triple("AST_HOST", r["assistant_host"]),
        triple("AST", r["assistant_addition"]),
        f'COMPOSE_MIN="{r["assistant_compose_minimum"]}"',
    ])


def values_with_additions(values, additions):
    return tuple(value + sum(extra[i] for extra in additions) for i, value in enumerate(values))


def docs_table():
    r = REQUIREMENTS
    rows = [
        "| Профиль | Ядра / память, ГБ / свободный диск, ГБ (минимум) | Средний | С запасом |",
        "|---|---|---|---|",
    ]
    for profile, name in (("combined", "Портал с сервисами"), ("services", "Отдельная ВМ сервисов")):
        for with_vision, with_assistant in ((False, False), (True, False), (False, True), (True, True)):
            flags = ["--services-only"] if profile == "services" else []
            additions = []
            if with_vision:
                flags.append("--vision")
                additions.append(r["vision_addition"])
            if with_assistant:
                flags.append("--with-assistant")
                additions.append(r["assistant_addition"])
            label = name + (f' (`{" ".join(flags)}`)' if flags else "")
            cells = [
                " / ".join(map(str, values_with_additions(r[profile][level], additions))) if level in r[profile] else "—"
                for level in ("minimum", "medium", "reserve")
            ]
            rows.append(f'| {label} | {" | ".join(cells)} |')
    host = " / ".join(map(str, r["assistant_host"]))
    rows.append(f"| Только помощник (`--assistant-host`) | {host} | — | — |")
    rows.extend([
        "",
        "Зрение добавляет " + " / ".join(map(str, r["vision_addition"])) + " к выбранному уровню.",
        "Совместное размещение помощника добавляет " + " / ".join(map(str, r["assistant_addition"])) + ".",
        f'Для помощника нужен Docker Compose {r["assistant_compose_minimum"]} или новее.',
    ])
    return "\n".join(rows)


def update(path, begin, end, generated, check):
    path = ROOT / path
    source = path.read_text(encoding="utf-8")
    if source.count(begin) != 1 or source.count(end) != 1:
        raise ValueError(f"Missing or duplicate generated markers: {path.name}")
    before, remainder = source.split(begin + "\n", 1)
    _, after = remainder.split(end + "\n", 1)
    result = before + begin + "\n" + generated + "\n" + end + "\n" + after
    if result == source:
        return True
    if check:
        print(f"Outdated requirements: {path.name}")
        return False
    path.write_text(result, encoding="utf-8", newline="\n")
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Fail if committed generated sections are stale")
    args = parser.parse_args()
    r = REQUIREMENTS
    results = [
        update("toolsai_check.sh", "# BEGIN GENERATED REQUIREMENTS", "# END GENERATED REQUIREMENTS", shell_thresholds(), args.check),
        update("toolsai_check.php", "// BEGIN GENERATED REQUIREMENTS", "// END GENERATED REQUIREMENTS",
               f'const TOOLSAI_MIN_DISK_GB = {r["combined"]["minimum"][2]};', args.check),
        update("README.md", "<!-- BEGIN GENERATED REQUIREMENTS -->", "<!-- END GENERATED REQUIREMENTS -->", docs_table(), args.check),
    ]
    return 0 if all(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())

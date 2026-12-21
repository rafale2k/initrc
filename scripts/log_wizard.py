#!/usr/bin/env python3
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys
from collections import Counter

# ANSIカラー（視認性向上）
C_RED = "\033[91m"
C_CYAN = "\033[96m"
C_YELLOW = "\033[93m"
C_END = "\033[0m"

DEFAULT_MODEL = "gemini-3.8-flash"
MODEL_NAME_RE = re.compile(r"^[a-zA-Z0-9][a-zA-Z0-9.\-_\/]*$")


def get_active_model():
    model = os.environ.get("AI_ASSIST_MODEL", DEFAULT_MODEL)
    # 脆弱性対策: OSコマンドインジェクションや引数インジェクションを防ぐため、
    # モデル名として安全な文字（英数字、ドット、ハイフン、アンダースコア、スラッシュ）のみを許可する。
    if not MODEL_NAME_RE.match(model):
        return DEFAULT_MODEL
    return model


def analyze_with_llm(raw_log, llm_path=None):
    # Gemini Flash 等への「ズバッと」プロンプト
    prompt = f"以下の1行のログから、何が起きているか、攻撃の予兆か、具体的な対策を30文字以内でズバッと指摘せよ。余計な挨拶は不要。\n\n{raw_log}"

    model = get_active_model()

    if llm_path is None:
        llm_path = shutil.which("llm")
    if not llm_path:
        return "LLM Error: llm command not found"

    cmd = [llm_path, prompt, "-m", model]
    if "gemini-3." in model:
        cmd.extend(["-o", "thinking_level", "low"])

    try:
        # llm コマンドを実行 (ハング防止のためタイムアウトを設定)
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=True,
            timeout=15,
        )
        return result.stdout.strip().replace("\n", " ")
    except (subprocess.TimeoutExpired, subprocess.CalledProcessError, OSError) as e:
        return f"LLM Error: {str(e)[:30]}"


def analyze_logs():
    if sys.stdin.isatty():
        print("Usage: docker logs <id> 2>&1 | lz")
        return

    # キーワード：これらが含まれる行を「異常」とみなす (事前コンパイル正規表現で高速判定)
    keyword_re = re.compile(
        r"error|failed|warning|critical|404|500|denied", re.IGNORECASE
    )

    counts = Counter()

    for line in sys.stdin:
        line_strip = line.strip()
        if not line_strip:
            continue

        if keyword_re.search(line_strip):
            # ログ行をそのままキーにして集計（重複排除はLLM側でもできる）
            counts[line_strip] += 1

    if not counts:
        print(f"{C_CYAN}✨ 異常ログは見つかりませんでした。{C_END}")
        return

    model = get_active_model()
    print(f"\n{C_YELLOW}🚀 {model} Analysis (Top 3 Errors){C_END}")
    print("-" * 70)

    top_errors = counts.most_common(3)

    # 複数同時にLLMを呼び出して高速化
    cached_llm_path = shutil.which("llm")
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as executor:
        analyses = list(
            executor.map(lambda x: analyze_with_llm(x[0], cached_llm_path), top_errors)
        )

    for i, ((msg, count), analysis) in enumerate(zip(top_errors, analyses), 1):
        print(f"{C_CYAN}Rank {i} ({count}回発生):{C_END}")
        print(f"  Log: {msg[:100]}...")  # 長すぎる場合はカット
        print(f"  {C_RED}💡 解析結果: {analysis}{C_END}\n")


if __name__ == "__main__":
    analyze_logs()

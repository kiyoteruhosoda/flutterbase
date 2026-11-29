# Skill: 品質改善モードで届いた報告を解析して直す

品質改善モード（ADR-0020）で端末から届いた報告を読み、原因を突き止めて直す手順。

## 1. 報告を取り出す

報告は**対のウェブアプリ**（fastapitemplate 由来）の DB にある。読み方は 2 通り。

- **画面**: 対のウェブアプリの管理画面の「診断の報告」（権限 `diagnostics:view`。admin は持つ）
- **機械（Claude）**: 対のウェブアプリの機械の口（fastapitemplate ADR-0087）
  1. assay から `client_credentials` でトークンを取る（宛名はそのアプリの `MACHINE_AUDIENCE`）
  2. `POST /api/machine/token` でアプリのトークンに換える。許可簿 `MACHINE_CLIENTS` の `operations` に
     `diagnostics:view` が要る（deploy-repo の宣言で足す）
  3. 一覧と 1 件を読む。口の正確な形と例はサーバー側の `docs/OPERATIONS.md`（「診断の報告」）と
     task #1141 のコメントにある

## 2. 1 件を読む

報告の中身（`POST /api/app/diagnostics` の本文。ADR-0020）:

| 項目 | 見どころ |
|---|---|
| `reason` | `crash`（どこでも捕まえられなかった）・`error`（`error` のログ）・`manual`（持ち主が送った） |
| `comment` | 手動のとき、何をしていたか |
| `app.git_commit` / `version` / `build_number` | **どのコードで起きたか**。直す前に必ずこの commit を開く |
| `device` | 機種・OS・言語・タイムゾーン。端末や言語に依る不具合の手がかり |
| `installation_id` | 同じ端末（同じ同意）からの報告をまとめる |
| `logs[]` | 古い順。最後のほうの `error` と、その前の `info` / `warning` の流れを読む |

- `crash` は最後の `[Uncaught] …` の行の `stack_trace` が本体。`error` は最後の `error` の行
- ログの時刻は UTC（`Z`）。持ち主に伝えるときは UTC+9 に直して書く
- 同じ `installation_id`・同じスタックが何通も来ていれば、繰り返し起きている（1 分・10 分ごとに 1 通に間引かれている）

## 3. コードと突き合わせる

```bash
git -C <アプリのリポジトリ> fetch
git -C <アプリのリポジトリ> show <git_commit>:lib/…   # スタックの行をその版で読む
```

- スタックトレースの `package:<app>/…dart:行:桁` を、**報告の commit のファイル**で開く（main は先へ進んでいる）
- 今の main でも同じところが残っているかを確かめてから直す
- 直す PR には報告の id（`report_id`）と、どの行から分かったかを書く。再発を防ぐ試験を足す

## 4. 気を付けること

- 報告には持ち主の操作の記録が入る。課題やコミットに**ログを丸ごと貼らない**（要る行だけ）
- 報告は既定で 30 日たつと消える。直すのに要る行は課題に写しておく
- アプリ側の送る仕組みそのものの不具合は、`[Quality]` で始まるログの行を見る

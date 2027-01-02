# 公開環境の確認案（Issue #59）

通常の spec/ と分離している。DB 接続や Rails runner は不要。実行する場合は必ずこの版を収めたディレクトリを Docker の作業ディレクトリに指定する。古い production_specs/ を使わない。以下は本人が承認後に使う手順であり、実行済みの記録ではない。

## 前提

- 最新の CI 結果、Render の対象サービス・デプロイ済みコミット・HTTPS ホストを照合する。許可先は emotion-compass-gu1r.onrender.com のみ。別のホストへは接続しない。
- まずオフラインの設定テストを実行する。公開環境に対する確認の対象・日時・読み取りまたは書き込みの別は本人が決める。設定テストでは公開先 URL と書き込みフラグを空にする。HTTP とブラウザ起動はテスト内で遮断し、再試行の確認には模擬応答のみを使う。
- 例の Docker コマンドはリポジトリのルートから、修正案の worktree がある間に使う。マージ後は確認したコミットのマウント先に合わせる。通常テストの .rspec は読み込まない。

```sh
docker compose exec -T -w /app/tmp/worktrees/issue59 -e RAILS_ENV=test -e BUNDLE_FROZEN=true -e OPENAI_API_KEY= -e PRODUCTION_BASE_URL= -e ALLOW_PRODUCTION_WRITE_TESTS= web bundle exec rspec --options /dev/null --require ./production_specs/spec_helper production_specs/configuration_spec.rb
```

## 読み取り確認

本人が許可した場合のみ、上のコマンドの `-e PRODUCTION_BASE_URL=` を `-e PRODUCTION_BASE_URL=https://emotion-compass-gu1r.onrender.com` に置き換え、末尾を `production_specs/read_only_smoke_spec.rb` にする。HTTPS GET のみで /up、/、/users/sign_up のステータスと HTML を確認する。ブラウザは起動せず、リダイレクトも辿らない。/up の成功だけでは配信中のコミットは分からない。

## 登録・退会の確認

実行のたびに、本人が対象ホスト・新規登録・ログイン・作成したアカウントの退会を明示的に承認すること。フラグだけを承認の代わりにしない。無人実行・CI への接続は禁止。本人が端末を操作し、固有の試験用アカウントのみを使う。

- 読み取り確認用のコマンドから `-T` を外し、`-e ALLOW_PRODUCTION_WRITE_TESTS=` を `-e ALLOW_PRODUCTION_WRITE_TESTS=YES` に置き換える。末尾は `--fail-fast production_specs/write_registration_spec.rb` とする。フラグはそのコマンドだけに渡す。端末で表示先と予定のホスト名が一致する場合のみ入力する。skip は成功として記録しない。
- 正常系はランダムな試験用アドレスで登録し、ダッシュボード・登録完了通知・現在のメールを照合する。異常系は短いパスワードでエラーとログイン拒否を確認する。想定外の登録に備え、異常系も送信時から後処理の対象にする。
- 削除はその実行で生成したアドレスとログイン中のアドレスが一致する時だけ。現在のパスワードと確認チェックを使い、トップへの遷移・退会通知・同じ情報での再ログイン拒否まで確認する。拒否だけでは削除成功としない。
- 試験用参照番号は先頭8文字だけを表示する。これは調査用の手掛かりであり、削除対象の判定には使わない。実施時刻とともに非公開で管理し、認証情報・生ログを Issue や CI に載せない。中断・不一致・タイムアウトは残存未確認として記録し、新規作成や削除を繰り返さない。過去のアカウントをこのスクリプトで削除しない。

## CI 方針

通常 CI への本番接続は見送る。対象 SHA と Render のデプロイ完了を保証できず、書き込みには個別の本人承認と後処理が必要なため。設定テストのオフライン実行のみ将来の候補。実行対象と失敗時の後処理が確認できるまで自動化しない。

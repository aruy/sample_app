# 認証バックエンド（Rails API）実装仕様書  
**対象:** Codex / 実装担当向け  
**版:** v2.0  
**目的:** FreeRADIUS の `rlm_rest` から呼び出される Rails API を実装し、Active Directory 認証 + TOTP 二要素認証を行う

---

## 1. システム概要

本システムは、FreeRADIUS の `rlm_rest` モジュールから送信される認証リクエストを受け付ける **内部向け Rails API** である。  
受信した `username` と `password`（実体は「ADパスワード + 6桁OTP」の連結文字列）をもとに、以下を順に行う。

1. 入力検証
2. 連結文字列の分離
3. Active Directory に対する LDAP bind 認証
4. ローカルDBに保持した TOTP シークレットによる OTP 検証
5. リプレイ攻撃対策
6. 認証結果を HTTP ステータスで返却

### 全体構成

```text
iOS アプリ
  └ ID / PW 入力
  └ 内部でTOTP生成
  └ password + otp を送信

↓ OpenVPN

SoftEther
↓ RADIUS

FreeRADIUS (rlm_rest)
↓ HTTP POST(JSON)

Rails API
  ├ AD 認証 (LDAP bind)
  └ TOTP 検証 (ROTP)
```

### この API の責務

- FreeRADIUS からの認証要求を受ける
- `password + otp` の分離
- AD 認証
- TOTP 検証
- OTP リプレイ防止
- 認証成否を HTTP ステータスで返す

### この API がやらないこと

- VPN 接続制御そのもの
- TOTP コード生成
- QR 表示画面の提供
- 一般公開向けのユーザーログインUI

---

## 2. 採用方針

### 採用する実装方針

1. **Rails API を認証バックエンドとして使う**
   - FreeRADIUS の `rlm_rest` から HTTP POST で呼ぶ

2. **AD 認証は LDAP bind で行う**
   - `net-ldap` gem を利用
   - `username@AD_DOMAIN` 形式で bind を試行

3. **OTP 検証は `rotp` で行う**
   - 自前 iOS アプリが生成した TOTP を Rails 側で検証する
   - Google Authenticator そのものは不要
   - 標準 TOTP 互換であればよい

4. **OTP シークレットはローカルDBに保持する**
   - `users` テーブルで管理する

5. **リプレイ対策を行う**
   - `last_otp_timestamp` を保持し、再利用を拒否する

6. **API は内部ネットワーク専用で使う**
   - Bearer トークン認証を行う
   - 可能なら FreeRADIUS サーバの送信元 IP 制限も併用する

---

## 3. API エンドポイント仕様

### エンドポイント

- **パス:** `/api/v1/auth/radius`
- **メソッド:** `POST`

### API 認証

Bearer トークン認証を必須とする。

#### リクエストヘッダ

```http
Content-Type: application/json
Authorization: Bearer <API_BEARER_TOKEN>
```

### リクエストボディ

```json
{
  "username": "nakashima",
  "password": "MyPassw0rd123456"
}
```

#### 項目説明

- `username`
  - AD のユーザー名
  - 想定は `sAMAccountName`
- `password`
  - 実体は `ADパスワード + 6桁OTP`
  - 例: `MyPassw0rd123456`

---

## 4. レスポンス仕様

FreeRADIUS 側は **HTTP ステータスコード** をもとに認証成否を判定する。  
レスポンスボディはログ用途の簡潔な JSON を返す。

### 認証成功

- **HTTP 200 OK**

```json
{
  "status": "success",
  "message": "Authentication successful"
}
```

### 認証失敗

- **HTTP 401 Unauthorized**

```json
{
  "status": "failure",
  "message": "Authentication failed"
}
```

### 不正リクエスト

- **HTTP 400 Bad Request**

```json
{
  "status": "error",
  "message": "Invalid request"
}
```

### 内部エラー

- **HTTP 500 Internal Server Error** または **503 Service Unavailable**

```json
{
  "status": "error",
  "message": "Internal error"
}
```

### ステータス使い分けルール

- `200`
  - 認証成功
- `401`
  - 認証失敗全般
  - OTP欠落
  - AD bind失敗
  - ユーザー未登録
  - OTP不一致
  - OTP再利用
- `400`
  - JSON不正
  - 必須項目不足
- `500` / `503`
  - LDAP到達不可
  - DB障害
  - 想定外例外

---

## 5. ビジネスロジック詳細

コントローラは以下の順で処理すること。

### 5.1 Bearer トークン検証

- `Authorization` ヘッダを確認
- `Bearer <token>` 形式でなければ `401`
- `ENV["API_BEARER_TOKEN"]` と一致しなければ `401`

### 5.2 パラメータ検証

- `username` が空なら `400`
- `password` が空なら `400`

### 5.3 文字列分離

`password` の末尾6文字が数字であることを前提とする。  
以下の正規表現で分離する。

```ruby
\A(.*)(\d{6})\z
```

#### 分離ルール

- 前半: `ad_password`
- 後半: `otp`

#### 分離失敗時

- `401 Unauthorized`
- 理由: OTP が付与されていない扱い

### 5.4 AD（LDAP）認証

`net-ldap` を使用する。

#### Bind情報

- Bind DN / UPN:
  - `#{username}@#{ENV["AD_DOMAIN"]}`
- Password:
  - `ad_password`

#### LDAP 接続先

- `ENV["AD_HOST"]`
- `ENV["AD_PORT"]`

#### 通信方式

- **LDAPS (636) を第一候補**
- 389 を使う場合は StartTLS を前提にする
- 平文LDAP前提では実装しない

#### 認証失敗時

- bind 失敗なら `401`

#### 接続障害時

- AD 到達不能や TLS エラーは `503` を返す

### 5.5 ユーザー取得

`username` をキーに `users` テーブルを検索する。

#### 取得ルール

- `username` は AD の `sAMAccountName` と一致すること
- 該当ユーザーが見つからなければ `401`

### 5.6 TOTP 検証

`rotp` を使って検証する。

#### 検証ルール

- `totp_secret` を用いて TOTP オブジェクトを生成
- `otp` を検証
- 前後30秒のズレを許容する

#### 推奨実装方針

`last_otp_timestamp` を `after:` に渡して検証する。

例:

```ruby
totp.verify(
  otp,
  after: user.last_otp_timestamp,
  drift_behind: 30,
  drift_ahead: 30
)
```

#### 検証結果

- 成功時:
  - 使用されたタイムスタンプを返す
- 失敗時:
  - `nil`

### 5.7 リプレイ攻撃対策

`rotp.verify` の返却値を `verified_timestamp` とする。

- `verified_timestamp` が `nil` なら `401`
- 成功した場合は `user.last_otp_timestamp` を `verified_timestamp` で更新する

#### 更新時の注意

- 認証成功時のみ更新
- 更新は DB トランザクションで安全に行う
- 同時実行対策として必要なら `lock!` も検討する

### 5.8 最終判定

- すべて成功 → `200`
- それ以外 → 適切な失敗レスポンス

---

## 6. データベース設計

### 6.1 users テーブル

| カラム名 | 型 | 制約 | 備考 |
|---|---|---|---|
| id | bigint | primary key |  |
| username | string | null: false, unique | AD の sAMAccountName と一致 |
| totp_secret | string | null: false | Base32 エンコードされた TOTP シークレット |
| last_otp_timestamp | integer | null: false, default: 0 | リプレイ攻撃対策用 |
| created_at | datetime | null: false |  |
| updated_at | datetime | null: false |  |

### 6.2 モデル要件

#### User モデル

- `username` は presence / uniqueness 必須
- `totp_secret` は presence 必須
- 将来的に以下の追加拡張を考慮してもよい
  - `active:boolean`
  - `last_authenticated_at:datetime`
  - `otp_failed_count:integer`

---

## 7. 必要 Gem

`Gemfile` に以下を追加すること。

```ruby
gem "net-ldap"
gem "rotp"
```

必要に応じて以下も検討可。

```ruby
gem "rack-attack"
```

- 内部APIでも過剰リクエスト対策をしたい場合に利用可能

---

## 8. 環境変数

以下を `.env` またはデプロイ先の secret 管理で設定すること。

| 環境変数 | 用途 |
|---|---|
| API_BEARER_TOKEN | FreeRADIUS → Rails API 呼び出し用固定トークン |
| AD_HOST | Active Directory / LDAP サーバホスト |
| AD_PORT | LDAP ポート。原則 636。389 を使う場合は StartTLS 前提 |
| AD_DOMAIN | 例: `corp.example.com` |
| LDAP_ENCRYPTION | `simple_tls` または `start_tls` |
| LDAP_VERIFY_CERT | `true` / `false` だが本番は `true` 前提 |

---

## 9. セキュリティ要件

### 9.1 ネットワーク制限

- 本 API は **外部公開しない**
- FreeRADIUS サーバからのみ到達可能にする
- firewall / security group / reverse proxy などで制限する

### 9.2 Bearer トークン

- 固定トークンは十分長いランダム値にする
- ログに出さない
- 定期ローテーションを検討する

### 9.3 LDAP 通信

- LDAPS または StartTLS を使用する
- 証明書検証を有効にする
- 平文 LDAP bind は不可

### 9.4 ログ

- 以下を平文ログに出さない
  - `password`
  - `ad_password`
  - `otp`
  - `totp_secret`
  - Bearer トークン

- ログ出力は以下程度に留める
  - username
  - 認証成功 / 失敗
  - 失敗種別（内部ログのみ）
  - 呼び出し元IP
  - request_id

### 9.5 OTPシークレット保護

最低限:
- Rails ログへ出さない
- 管理画面などで不用意に表示しない

将来的には以下も検討:
- DB暗号化
- credentials / KMS 連携
- attribute encryption

---

## 10. FreeRADIUS 連携前提

Rails API は FreeRADIUS `rlm_rest` から呼ばれる前提で実装する。  
FreeRADIUS 側では以下を設定する想定。

- `POST`
- `Content-Type: application/json`
- `Authorization: Bearer ...`
- ボディに `username`, `password` を含める

### Rails 側の前提

- FreeRADIUS が HTTP ステータスを見て Accept / Reject 判定する
- レスポンスボディは簡潔でよい
- タイムアウトに耐えるよう処理は軽く保つ

---

## 11. 実装要件（Codex向け）

Codex には以下を実装させること。

### 11.1 ルーティング

- `POST /api/v1/auth/radius`

### 11.2 コントローラ

- `Api::V1::Auth::RadiusController`
- `create` アクションを実装

### 11.3 実装方針

以下の責務をメソッド分割すること。

- Bearer トークン検証
- パラメータ検証
- `password + otp` 分離
- LDAP bind 認証
- TOTP 検証
- レスポンス返却

### 11.4 サービスオブジェクト化

可能なら以下のように切り出すこと。

- `RadiusAuthenticationService`
- `AdAuthenticator`
- `TotpVerifier`

### 11.5 エラーハンドリング

- 想定失敗は例外でなく分岐で返す
- 想定外例外のみ rescue して `500` or `503`
- レスポンスメッセージは簡潔にする

### 11.6 ログ方針

- 機微情報は絶対に出力しない
- `username` と `request_id` は出してよい
- 内部ログは failure reason を記録してよいが、レスポンスには出しすぎない

### 11.7 テスト

最低限以下を実装すること。

#### リクエストスペック
- Bearer トークンなし → 401
- username なし → 400
- password なし → 400
- OTP 形式不正 → 401
- AD 認証失敗 → 401
- user 不存在 → 401
- OTP 不一致 → 401
- OTP 再利用 → 401
- 正常系 → 200

#### サービススペック
- 文字列分離
- LDAP bind 成功 / 失敗
- TOTP 検証
- `after:` を使った再利用拒否

---

## 12. 実装イメージ（疑似コード）

```ruby
class Api::V1::Auth::RadiusController < ApplicationController
  skip_before_action :verify_authenticity_token

  def create
    return render_unauthorized unless valid_bearer_token?
    return render_bad_request("Invalid request") unless params[:username].present? && params[:password].present?

    result = RadiusAuthenticationService.call(
      username: params[:username],
      combined_password: params[:password]
    )

    case result.status
    when :success
      render json: { status: "success", message: "Authentication successful" }, status: :ok
    when :failure
      render json: { status: "failure", message: "Authentication failed" }, status: :unauthorized
    when :bad_request
      render json: { status: "error", message: "Invalid request" }, status: :bad_request
    else
      render json: { status: "error", message: "Internal error" }, status: :service_unavailable
    end
  end
end
```

---

## 13. 非機能要件

### タイムアウト
- FreeRADIUS 連携のため応答は短時間で返すこと
- LDAP タイムアウトは短めに設定すること

### 可用性
- API 障害時は FreeRADIUS 側で Reject 相当になることを前提とする
- 将来的には冗長化も検討可能

### 保守性
- 認証ロジックは service object に分離する
- AD 認証と OTP 検証を疎結合に保つ

---

## 14. 将来拡張

将来的には以下を拡張できる設計にしておくこと。

- QR 初期登録 API
- TOTP シークレット再発行 API
- 端末再登録 API
- 監査ログの蓄積
- ユーザー無効化
- 失敗回数によるロック
- 管理画面

---

## 15. まとめ

この仕様で実現したいことは以下。

- FreeRADIUS は REST 呼び出しのみ担当
- Rails が認証ロジックの中心
- AD はパスワード認証担当
- Rails DB は TOTP シークレット管理担当
- 自前 iOS アプリが生成した TOTP を Rails 側で検証する
- HTTP ステータスで Accept / Reject を返せる形にする

この構成により、PAM や FreeRADIUS 側へ複雑な OTP ロジックを埋め込まずに、Rails アプリケーションコードとして保守しやすい認証基盤を実装できる。

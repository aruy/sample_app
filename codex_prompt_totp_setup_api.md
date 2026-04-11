# Codex向け依頼文: OTP初期登録API 実装

あなたは Ruby on Rails のシニアエンジニアです。  
以下の仕様に従って、**OTP初期登録API** を Rails で実装してください。

---

## 🎯 目的

VPN接続用のOTP利用開始時に、ユーザー本人確認を行い、TOTPシークレットを発行・保存し、`otpauth://` URI を返す内部APIを実装してください。

このAPIは **初期登録専用** です。  
通常のVPN認証API（`/api/v1/auth/radius`）とは別物です。

---

## 🧱 システム概要

### このAPIの役割

- AD の ID / パスワードで本人確認
- Rails側 `users` テーブルのユーザー作成または取得
- `totp_secret` の発行
- `otpauth://` URI の生成
- iOSアプリが初期登録に使えるレスポンスを返す

### 全体構成

```text
初期登録時
iOSアプリ
  ↓
Rails API (/api/v1/totp/setup)
  ├ AD認証
  ├ User作成 or 取得
  ├ TOTP secret発行
  └ otpauth URI返却
```

---

## 📡 API仕様

### エンドポイント

`POST /api/v1/totp/setup`

### Headers

```http
Content-Type: application/json
```

### Request Body

```json
{
  "username": "nakashima",
  "password": "MyPassw0rd"
}
```

### パラメータ説明

- `username`
  - AD の `sAMAccountName`
- `password`
  - AD の本来のログインパスワード
  - OTPは含めない

---

## 📤 レスポンス仕様

### 成功
- HTTP 200

```json
{
  "status": "success",
  "message": "TOTP setup initialized",
  "data": {
    "username": "nakashima",
    "otpauth_uri": "otpauth://totp/YourService:nakashima?secret=BASE32SECRET&issuer=YourService",
    "issuer": "YourService"
  }
}
```

### 認証失敗
- HTTP 401

```json
{
  "status": "failure",
  "message": "Authentication failed"
}
```

### 不正リクエスト
- HTTP 400

```json
{
  "status": "error",
  "message": "Invalid request"
}
```

### 内部エラー
- HTTP 503

```json
{
  "status": "error",
  "message": "Internal error"
}
```

---

## 🧠 ビジネスロジック

### 1. パラメータ検証
- `username` が空なら 400
- `password` が空なら 400

### 2. AD認証
`net-ldap` を使用して LDAP bind を行うこと。

#### 認証情報
- Bind UPN: `#{username}@#{ENV["AD_DOMAIN"]}`
- Password: `password`

#### 接続設定
- host: `ENV["AD_HOST"]`
- port: `ENV["AD_PORT"]`
- encryption:
  - `simple_tls` または `start_tls`

#### 判定
- bind成功 → 次へ
- bind失敗 → 401
- LDAP接続エラー → 503

### 3. User 作成または取得
- `User.find_or_initialize_by(username: username)` を使用
- 新規なら作成
- 既存なら再利用

### 4. TOTPシークレット発行
- 新規ユーザーで `totp_secret` が空なら発行する
- `ROTP::Base32.random_base32` を使用
- 既存ユーザーは既存 `totp_secret` をそのまま再利用する

### 5. 登録状態更新
以下を保存すること。

- `totp_secret`
- `totp_registered_at`
- `active`

新規/初回登録時:
- `totp_registered_at = Time.current`
- `active = true`

既存ユーザー:
- `totp_secret` がある場合は再利用
- 既存データを壊さないこと

### 6. otpauth URI 生成
`rotp` を用いて生成すること。

例:

```ruby
totp = ROTP::TOTP.new(user.totp_secret, issuer: ENV["TOTP_ISSUER"])
otpauth_uri = totp.provisioning_uri(username)
```

### 7. 成功レスポンス
返却値には以下を含めること。

- `username`
- `otpauth_uri`
- `issuer`

---

## 🗄 DB設計

既存の `users` テーブルに以下がある前提、なければ migration を作成してください。

- `username:string`（null: false, unique）
- `totp_secret:string`（null: false を目指すが、移行途中は許容してもよい）
- `last_otp_timestamp:integer`（null: false, default: 0）
- `totp_registered_at:datetime`
- `active:boolean`（null: false, default: true）

---

## 🧩 実装構成

以下の構成で実装してください。

### Controller
- `Api::V1::Totp::SetupController`

### Services
- `AdAuthenticator`
- `TotpSetupService`

必要なら追加可:
- `TotpProvisioningUriBuilder`

---

## 🔐 セキュリティ要件

- `password` をログに出さない
- `totp_secret` をログに出さない
- `otpauth_uri` 全文をログに出さない
- HTTPS 前提
- LDAP は LDAPS または StartTLS 前提
- 外部公開しない前提

---

## 🧪 テスト要件

RSpec で以下を実装してください。

### Request spec
- usernameなし → 400
- passwordなし → 400
- AD認証失敗 → 401
- LDAP接続エラー → 503
- 新規ユーザー登録成功 → 200
- 既存ユーザー再取得成功 → 200

### Service spec
- AD認証成功 / 失敗
- 新規時に secret が生成される
- 既存時に secret を再利用する
- `otpauth_uri` が正しく生成される

---

## 📦 Gemfile 追記

以下を追加してください。

```ruby
gem "net-ldap"
gem "rotp"
```

---

## 🌱 環境変数

以下を利用してください。

- `AD_HOST`
- `AD_PORT`
- `AD_DOMAIN`
- `LDAP_ENCRYPTION`
- `LDAP_VERIFY_CERT`
- `TOTP_ISSUER`

---

## 🚀 出力要求

以下を **そのままコピペで動くレベル** で出力してください。

1. migration
2. model
3. controller
4. service objects
5. routes.rb
6. Gemfile追記
7. RSpec（request spec + service spec）

---

## 実装上の注意

- service object を必ず使う
- 責務は小さく分ける
- 想定失敗は分岐で返す
- 想定外例外のみ rescue する
- Rails標準に沿って書く
- 可読性重視
- テストしやすい設計にする

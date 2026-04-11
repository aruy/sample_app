# VPN認証基盤（SoftEther + FreeRADIUS + Rails API + AD + TOTP）

SoftEther VPN と FreeRADIUS を用いた VPN 接続に対し、Active Directory 認証と TOTP を組み合わせた認証基盤を提供する Rails アプリです。  
認証ロジックを Rails API に集約することで、AD による ID / パスワード認証、TOTP による二要素認証、OTP リプレイ攻撃対策、iOS アプリとの連携を一元的に扱います。

## Overview

本プロジェクトでは、VPN は入口、認証の本体は Rails に置く構成を採用しています。  
FreeRADIUS の `rlm_rest` から Rails API を呼び出し、AD 認証と OTP 検証を組み合わせて判定します。

実現していること:

- AD による ID / パスワード認証
- TOTP による二要素認証
- OTP リプレイ攻撃対策
- iOS アプリ向けの TOTP 初期登録
- 内部運用向けの QR 確認画面

## System Architecture

```text
[iOS接続アプリ]
  ├ ID/PW入力
  ├ TOTP生成
  └ password + otp を送信
        │
        ▼
[SoftEther VPN Server]
        │
        ▼
[FreeRADIUS (rlm_rest)]
        │
        ▼
[Rails API]
  ├ AD認証（LDAP bind）
  ├ TOTP検証（rotp）
  └ リプレイ防止
        │
        ├── [Active Directory]
        └── [PostgreSQL(users)]
```

## Authentication Model

### 2要素認証

- 第1要素: AD パスワード
- 第2要素: TOTP（6桁）

### クライアント側仕様

- OTP はユーザーに手入力させない
- iOS アプリ内部で TOTP を生成する
- VPN 接続時は `password + otp` を結合して送信する

例:

```text
password: MyPassw0rd
otp:      123456

送信値: MyPassw0rd123456
```

## Authentication Flows

このアプリは 2 つの認証フローを分離して扱います。

### 1. TOTP 初期登録

初回のみ、iOS アプリから `POST /api/v1/totp/setup` を呼び出します。

1. AD の `username` / `password` で本人確認
2. Rails 側の `users` レコードを作成または再利用
3. `totp_secret` を発行または既存値を再利用
4. `otpauth://` URI を返却
5. iOS アプリ側で Keychain などに secret を保存

### 2. VPN 接続時の通常認証

VPN 接続時は FreeRADIUS 経由で `POST /api/v1/auth/radius` を呼び出します。

1. Bearer トークンを検証
2. `password` から AD パスワードと 6 桁 OTP を分離
3. AD 認証
4. ローカル `users` テーブルから対象ユーザーを取得
5. TOTP を検証
6. `last_otp_timestamp` を更新してリプレイを防止

通常接続の全体像:

```text
1. iOSアプリ
   ID/PW入力
   OTP生成

2. SoftEther
   接続受付

3. FreeRADIUS
   RESTでRails API呼び出し

4. Rails API
   ├ password+otp分離
   ├ AD認証
   ├ OTP検証
   └ リプレイ防止

5. FreeRADIUS
   200 → Accept
   401 → Reject
```

## Main Endpoints

- `POST /api/v1/totp/setup`
- `POST /api/v1/auth/radius`
- `GET /users`
- `GET /users/:id`
- `GET /users/:id/totp_qr`

## Design Principles

### 責務分離

| コンポーネント | 役割 |
| --- | --- |
| iOSアプリ | 入力・OTP生成 |
| SoftEther | VPN入口 |
| FreeRADIUS | 認証中継 |
| Rails API | 認証ロジック |
| AD | パスワード認証 |
| DB | OTP管理 |

### なぜ Rails API を認証の中心に置くのか

- OTP 管理を柔軟に実装できる
- 初期登録フローを提供できる
- ログや監査ポイントを集約しやすい
- 将来的な QR 発行や再登録 API などに拡張しやすい

## API Specifications

### `POST /api/v1/totp/setup`

OTP 利用開始時の初期登録 API です。Bearer トークンは使わず、ユーザー自身の AD 認証で本人確認します。

Headers:

```http
Content-Type: application/json
```

Request body:

```json
{
  "username": "nakashima",
  "password": "MyPassw0rd"
}
```

- `username`: AD の `sAMAccountName`
- `password`: AD の本来のログインパスワード

Success response:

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

Failure responses:

- `401 Unauthorized`

```json
{
  "status": "failure",
  "message": "Authentication failed"
}
```

- `400 Bad Request`

```json
{
  "status": "error",
  "message": "Invalid request"
}
```

- `503 Service Unavailable`

```json
{
  "status": "error",
  "message": "Internal error"
}
```

### `POST /api/v1/auth/radius`

FreeRADIUS から呼ばれる通常認証 API です。Bearer トークンを必須とし、`password` には AD パスワードと 6 桁 OTP を連結して渡します。

Headers:

```http
Content-Type: application/json
Authorization: Bearer <API_BEARER_TOKEN>
```

Request body:

```json
{
  "username": "nakashima",
  "password": "MyPassw0rd123456"
}
```

- `username`: AD の `sAMAccountName`
- `password`: `AD password + 6 digit OTP`

Success response:

```json
{
  "status": "success"
}
```

Failure responses:

- `401 Unauthorized`

```json
{
  "status": "failure"
}
```

- `400 Bad Request`

```json
{
  "status": "error"
}
```

- `503 Service Unavailable`

```json
{
  "status": "error"
}
```

## Data Model

`users` テーブルは OTP 利用ユーザーを保持します。

- `username:string`
- `totp_secret:string`
- `last_otp_timestamp:integer`
- `totp_registered_at:datetime`
- `active:boolean`
- `created_at:datetime`
- `updated_at:datetime`

`active` が `false` のユーザーは通常認証の対象外です。

| カラム | 説明 |
| --- | --- |
| `username` | ADユーザーID |
| `totp_secret` | TOTPシークレット |
| `last_otp_timestamp` | リプレイ対策用タイムスタンプ |
| `totp_registered_at` | 登録日時 |
| `active` | 有効フラグ |

## Environment Variables

### Active Directory / LDAP

- `AD_HOST`
- `AD_PORT`
- `AD_DOMAIN`
- `LDAP_ENCRYPTION`
- `LDAP_VERIFY_CERT`

互換性のため `AD_ENCRYPTION` も利用可能です。  
暗号化方式は `simple_tls` または `start_tls` を想定しています。

### API / TOTP

- `API_BEARER_TOKEN`
- `TOTP_ISSUER`

`TOTP_ISSUER` 未設定時は `RADIUS Auth Backend` を使用します。

## Stack

- Ruby 3.x
- Rails 8
- PostgreSQL
- FreeRADIUS (`rlm_rest`)
- SoftEther VPN
- Active Directory (LDAP)
- `net-ldap`
- `rotp`
- `rqrcode`
- RSpec

## Setup

```bash
bundle install
bundle exec rails db:create
bundle exec rails db:migrate
bundle exec rails db:migrate RAILS_ENV=test
bundle exec rails db:seed
bin/rails server
```

## Seed Data

開発用サンプルユーザーが含まれています。

- `nakashima`
- `sato`
- `suzuki`

## Test

```bash
bundle exec rspec
```

request spec と service spec で、TOTP 初期登録 API と RADIUS 認証 API をカバーしています。

## Important Files

- [app/controllers/api/v1/totp/setup_controller.rb](/home/nakaj/src/sample_app/app/controllers/api/v1/totp/setup_controller.rb)
- [app/controllers/api/v1/auth/radius_controller.rb](/home/nakaj/src/sample_app/app/controllers/api/v1/auth/radius_controller.rb)
- [app/controllers/users_controller.rb](/home/nakaj/src/sample_app/app/controllers/users_controller.rb)
- [app/services/totp_setup_service.rb](/home/nakaj/src/sample_app/app/services/totp_setup_service.rb)
- [app/services/radius_authentication_service.rb](/home/nakaj/src/sample_app/app/services/radius_authentication_service.rb)
- [app/services/ad_authenticator.rb](/home/nakaj/src/sample_app/app/services/ad_authenticator.rb)
- [app/services/totp_verifier.rb](/home/nakaj/src/sample_app/app/services/totp_verifier.rb)
- [app/models/user.rb](/home/nakaj/src/sample_app/app/models/user.rb)

## Security Notes

- `password` をログに出さない
- `totp_secret` をログに出さない
- `otpauth_uri` 全文をログに出さない
- API は内部ネットワーク運用を前提とする
- `POST /api/v1/totp/setup` は外部公開しない
- LDAP は LDAPS または StartTLS を使う
- HTTPS 経由でのみ利用する

### リプレイ対策

TOTP 検証では `last_otp_timestamp` を用いて、同じ OTP の再利用を防ぎます。

```ruby
totp.verify(
  otp,
  after: last_otp_timestamp,
  drift_behind: 30,
  drift_ahead: 30
)
```

### アクセス制御

- Rails API は内部ネットワーク限定での運用を前提とする
- RADIUS 認証 API は FreeRADIUS からの呼び出しを想定する
- `POST /api/v1/auth/radius` は Bearer トークンで保護する

## Operational Notes

- TOTP は時刻同期に依存するため、サーバー側で NTP を必須とする
- 端末変更時の OTP 再登録フローは別 API として追加予定
- Rails API 障害時は FreeRADIUS 側で認証不可となる

## Future Work

- QR 発行 API の拡張
- OTP 再発行 / 再登録 API
- 管理画面
- ロックアウト制御
- 監査ログ

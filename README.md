# OTP Provisioning And RADIUS Backend

Active Directory 認証と TOTP を組み合わせて、VPN 接続向けの認証基盤を提供する Rails アプリです。  
FreeRADIUS の `rlm_rest` から呼ばれる通常認証 API と、iOS アプリ向けの TOTP 初期登録 API、さらに内部運用向けの QR 確認画面をまとめています。

## Overview

このアプリは 2 つの認証フローを分離して扱います。

### 1. TOTP 初期登録

初回のみ、iOS アプリから `POST /api/v1/totp/setup` を呼び出します。

1. AD の `username` / `password` で本人確認
2. Rails 側の `users` レコードを作成または再利用
3. `totp_secret` を発行または既存値を再利用
4. `otpauth://` URI を返却

### 2. VPN 接続時の通常認証

VPN 接続時は FreeRADIUS 経由で `POST /api/v1/auth/radius` を呼び出します。

1. Bearer トークンを検証
2. `password` から AD パスワードと 6 桁 OTP を分離
3. AD 認証
4. ローカル `users` テーブルから対象ユーザーを取得
5. TOTP を検証
6. `last_otp_timestamp` を更新してリプレイを防止

## Main Endpoints

- `POST /api/v1/totp/setup`
- `POST /api/v1/auth/radius`
- `GET /users`
- `GET /users/:id`
- `GET /users/:id/totp_qr`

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

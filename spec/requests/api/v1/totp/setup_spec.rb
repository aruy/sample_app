require "rails_helper"

RSpec.describe "POST /api/v1/totp/setup", type: :request do
  let(:headers) do
    {
      "CONTENT_TYPE" => "application/json"
    }
  end

  it "returns 400 when username is missing" do
    post "/api/v1/totp/setup",
         params: { password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body)).to eq(
      "status" => "error",
      "message" => "Invalid request"
    )
  end

  it "returns 400 when password is missing" do
    post "/api/v1/totp/setup",
         params: { username: "nakashima" }.to_json,
         headers: headers

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body)).to eq(
      "status" => "error",
      "message" => "Invalid request"
    )
  end

  it "returns 401 when ad authentication fails" do
    allow(TotpSetupService).to receive(:call).and_return(
      TotpSetupService::Result.new(status: :failure)
    )

    post "/api/v1/totp/setup",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:unauthorized)
    expect(JSON.parse(response.body)).to eq(
      "status" => "failure",
      "message" => "Authentication failed"
    )
  end

  it "returns 503 when ldap is unavailable" do
    allow(TotpSetupService).to receive(:call).and_return(
      TotpSetupService::Result.new(status: :service_unavailable)
    )

    post "/api/v1/totp/setup",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:service_unavailable)
    expect(JSON.parse(response.body)).to eq(
      "status" => "error",
      "message" => "Internal error"
    )
  end

  it "returns 200 for a newly provisioned user" do
    response_body = {
      username: "nakashima",
      otpauth_uri: "otpauth://totp/YourService:nakashima?secret=BASE32SECRET&issuer=YourService",
      issuer: "YourService"
    }
    allow(TotpSetupService).to receive(:call).and_return(
      TotpSetupService::Result.new(status: :success, data: response_body)
    )

    post "/api/v1/totp/setup",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)).to eq(
      "status" => "success",
      "message" => "TOTP setup initialized",
      "data" => response_body.stringify_keys
    )
  end

  it "returns 200 for an existing user" do
    response_body = {
      username: "nakashima",
      otpauth_uri: "otpauth://totp/YourService:nakashima?secret=BASE32SECRET&issuer=YourService",
      issuer: "YourService"
    }
    allow(TotpSetupService).to receive(:call).and_return(
      TotpSetupService::Result.new(status: :success, data: response_body)
    )

    post "/api/v1/totp/setup",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body).dig("data", "username")).to eq("nakashima")
  end

  it "returns 429 after too many recent failures" do
    5.times do
      AuthAuditLog.create!(
        endpoint: "api/v1/totp/setup",
        username: "nakashima",
        ip_address: "127.0.0.1",
        outcome: "failure",
        detail: "Authentication failed",
        status_code: 401
      )
    end

    post "/api/v1/totp/setup",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:too_many_requests)
    expect(JSON.parse(response.body)).to eq(
      "status" => "error",
      "message" => "Too many attempts. Try again later."
    )
    expect(AuthAuditLog.last&.outcome).to eq("rate_limited")
  end
end

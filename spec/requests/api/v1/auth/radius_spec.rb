require "rails_helper"

RSpec.describe "POST /api/v1/auth/radius", type: :request do
  let(:token) { "radius-token" }
  let!(:user) do
    User.create!(
      username: "nakashima",
      totp_secret: ROTP::Base32.random_base32,
      last_otp_timestamp: 0,
      active: true
    )
  end
  let(:headers) do
    {
      "CONTENT_TYPE" => "application/json",
      "Authorization" => "Bearer #{token}"
    }
  end

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("API_BEARER_TOKEN").and_return(token)
  end

  it "returns 200 for valid credentials and otp" do
    success_result = RadiusAuthenticationService::Result.new(status: :success)
    allow(RadiusAuthenticationService).to receive(:call).and_return(success_result)

    post "/api/v1/auth/radius",
         params: { username: "nakashima", password: "MyPassw0rd123456" }.to_json,
         headers: headers

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)).to eq("status" => "success")
    expect(AuthAuditLog.last&.outcome).to eq("success")
  end

  it "returns 401 when bearer token is missing" do
    post "/api/v1/auth/radius",
         params: { username: "nakashima", password: "MyPassw0rd123456" }.to_json,
         headers: { "CONTENT_TYPE" => "application/json" }

    expect(response).to have_http_status(:unauthorized)
    expect(JSON.parse(response.body)).to eq("status" => "failure")
  end

  it "returns 400 when username is missing" do
    post "/api/v1/auth/radius",
         params: { password: "MyPassw0rd123456" }.to_json,
         headers: headers

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body)).to eq("status" => "error")
  end

  it "returns 400 when password is missing" do
    post "/api/v1/auth/radius",
         params: { username: "nakashima" }.to_json,
         headers: headers

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body)).to eq("status" => "error")
  end

  it "returns 401 when otp is missing" do
    failure_result = RadiusAuthenticationService::Result.new(status: :failure)
    allow(RadiusAuthenticationService).to receive(:call).and_return(failure_result)

    post "/api/v1/auth/radius",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:unauthorized)
    expect(JSON.parse(response.body)).to eq("status" => "failure")
  end

  it "returns 401 when ad authentication fails" do
    failure_result = RadiusAuthenticationService::Result.new(status: :failure)
    allow(RadiusAuthenticationService).to receive(:call).and_return(failure_result)

    post "/api/v1/auth/radius",
         params: { username: "nakashima", password: "MyPassw0rd123456" }.to_json,
         headers: headers

    expect(response).to have_http_status(:unauthorized)
    expect(user.reload.failed_auth_attempts_count).to eq(1)
    expect(AuthAuditLog.last&.outcome).to eq("failure")
  end

  it "returns 401 when otp verification fails" do
    failure_result = RadiusAuthenticationService::Result.new(status: :failure)
    allow(RadiusAuthenticationService).to receive(:call).and_return(failure_result)

    post "/api/v1/auth/radius",
         params: { username: "nakashima", password: "MyPassw0rd123456" }.to_json,
         headers: headers

    expect(response).to have_http_status(:unauthorized)
  end

  it "returns 401 when otp is replayed" do
    failure_result = RadiusAuthenticationService::Result.new(status: :failure)
    allow(RadiusAuthenticationService).to receive(:call).and_return(failure_result)

    post "/api/v1/auth/radius",
         params: { username: "nakashima", password: "MyPassw0rd123456" }.to_json,
         headers: headers

    expect(response).to have_http_status(:unauthorized)
  end

  it "returns 429 after too many recent failures" do
    5.times do
      AuthAuditLog.create!(
        endpoint: "api/v1/auth/radius",
        username: user.username,
        ip_address: "127.0.0.1",
        outcome: "failure",
        detail: "Authentication failed",
        status_code: 401
      )
    end

    post "/api/v1/auth/radius",
         params: { username: user.username, password: "MyPassw0rd123456" }.to_json,
         headers: headers

    expect(response).to have_http_status(:too_many_requests)
    expect(JSON.parse(response.body)).to eq(
      "status" => "error",
      "message" => "Too many attempts. Try again later."
    )
    expect(AuthAuditLog.last&.outcome).to eq("rate_limited")
  end
end

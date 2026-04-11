require "rails_helper"

RSpec.describe "POST /api/v1/totp/reissue", type: :request do
  let(:headers) do
    {
      "CONTENT_TYPE" => "application/json"
    }
  end

  it "returns 400 when username is missing" do
    post "/api/v1/totp/reissue",
         params: { password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body)).to eq(
      "status" => "error",
      "message" => "Invalid request"
    )
  end

  it "returns 401 when ad authentication fails" do
    allow(TotpReissueService).to receive(:call).and_return(
      TotpReissueService::Result.new(status: :failure)
    )

    post "/api/v1/totp/reissue",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:unauthorized)
    expect(JSON.parse(response.body)).to eq(
      "status" => "failure",
      "message" => "Authentication failed"
    )
  end

  it "returns 503 when ldap is unavailable" do
    allow(TotpReissueService).to receive(:call).and_return(
      TotpReissueService::Result.new(status: :service_unavailable)
    )

    post "/api/v1/totp/reissue",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:service_unavailable)
    expect(JSON.parse(response.body)).to eq(
      "status" => "error",
      "message" => "Internal error"
    )
  end

  it "returns 200 with a newly issued provisioning uri" do
    response_body = {
      username: "nakashima",
      otpauth_uri: "otpauth://totp/YourService:nakashima?secret=BASE32SECRET&issuer=YourService",
      issuer: "YourService"
    }
    allow(TotpReissueService).to receive(:call).and_return(
      TotpReissueService::Result.new(status: :success, data: response_body)
    )

    post "/api/v1/totp/reissue",
         params: { username: "nakashima", password: "MyPassw0rd" }.to_json,
         headers: headers

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)).to eq(
      "status" => "success",
      "message" => "TOTP secret reissued",
      "data" => response_body.stringify_keys
    )
  end
end

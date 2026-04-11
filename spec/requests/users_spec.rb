require "rails_helper"

RSpec.describe "Users", type: :request do
  let(:user) do
    User.create!(
      username: "nakashima",
      totp_secret: ROTP::Base32.random_base32,
      last_otp_timestamp: 0,
      failed_auth_attempts_count: 2,
      last_failed_auth_at: Time.zone.parse("2026-04-11 10:00:00 UTC"),
      last_auth_success_at: Time.zone.parse("2026-04-11 09:00:00 UTC")
    )
  end

  before do
    AuthAuditLog.create!(
      endpoint: "api/v1/auth/radius",
      username: "nakashima",
      ip_address: "127.0.0.1",
      outcome: "failure",
      detail: "OTP verification failed",
      status_code: 401
    )
  end

  describe "GET /users" do
    it "renders the user list with operations data" do
      user

      get users_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("OTP QR Directory")
      expect(response.body).to include("Recent Authentication Events")
      expect(response.body).to include("Users Requiring Attention")
      expect(response.body).to include(user.username)
    end
  end

  describe "GET /users/:id" do
    it "renders the otp setup page with auth activity" do
      get user_path(user)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(user.username)
      expect(response.body).to include("OTP Setup")
      expect(response.body).to include("Recent Events")
      expect(response.body).to include("OTP verification failed")
      expect(response.body).to include(user.totp_secret)
      expect(response.body).to include("<svg")
    end
  end

  describe "GET /users/:id/totp_qr" do
    it "returns the otp qr code as svg" do
      get totp_qr_user_path(user)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("image/svg+xml")
      expect(response.body).to include("<svg")
    end
  end
end

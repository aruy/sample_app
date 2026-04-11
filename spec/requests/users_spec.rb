require "rails_helper"

RSpec.describe "Users", type: :request do
  let(:user) do
    User.create!(
      username: "nakashima",
      totp_secret: ROTP::Base32.random_base32,
      last_otp_timestamp: 0
    )
  end

  describe "GET /users" do
    it "renders the user list with a qr link" do
      user

      get users_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("OTP QR Directory")
      expect(response.body).to include(user.username)
    end
  end

  describe "GET /users/:id" do
    it "renders the otp setup page" do
      get user_path(user)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(user.username)
      expect(response.body).to include("OTP Setup")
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

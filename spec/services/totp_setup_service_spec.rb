require "rails_helper"

RSpec.describe TotpSetupService, type: :service do
  describe ".call" do
    around do |example|
      original_issuer = ENV["TOTP_ISSUER"]
      ENV["TOTP_ISSUER"] = "YourService"
      example.run
      ENV["TOTP_ISSUER"] = original_issuer
    end

    it "returns bad_request when username is blank" do
      result = described_class.call(username: "", password: "MyPassw0rd")

      expect(result).to be_bad_request
    end

    it "returns failure when ad authentication fails" do
      allow(AdAuthenticator).to receive(:call).and_return(
        AdAuthenticator::Result.new(status: :failure)
      )

      result = described_class.call(username: "nakashima", password: "MyPassw0rd")

      expect(result).to be_failure
    end

    it "returns service_unavailable when ldap is unavailable" do
      allow(AdAuthenticator).to receive(:call).and_return(
        AdAuthenticator::Result.new(status: :service_unavailable)
      )

      result = described_class.call(username: "nakashima", password: "MyPassw0rd")

      expect(result).to be_service_unavailable
    end

    it "creates a user and secret for first-time setup" do
      allow(AdAuthenticator).to receive(:call).and_return(
        AdAuthenticator::Result.new(status: :success)
      )

      result = described_class.call(username: "nakashima", password: "MyPassw0rd")
      user = User.find_by!(username: "nakashima")

      expect(result).to be_success
      expect(user.totp_secret).to be_present
      expect(user.totp_registered_at).to be_present
      expect(user.active).to eq(true)
      expect(result.data[:otpauth_uri]).to include("otpauth://totp/")
      expect(result.data[:issuer]).to eq("YourService")
    end

    it "reuses the existing secret for an existing user" do
      user = User.create!(
        username: "nakashima",
        totp_secret: "BASE32SECRETBASE32",
        last_otp_timestamp: 0,
        totp_registered_at: 2.days.ago,
        active: true
      )
      allow(AdAuthenticator).to receive(:call).and_return(
        AdAuthenticator::Result.new(status: :success)
      )

      result = described_class.call(username: user.username, password: "MyPassw0rd")

      expect(result).to be_success
      expect(user.reload.totp_secret).to eq("BASE32SECRETBASE32")
      expect(result.data[:otpauth_uri]).to include("secret=BASE32SECRETBASE32")
    end

    it "reactivates an existing inactive user without rotating the secret" do
      user = User.create!(
        username: "nakashima",
        totp_secret: "BASE32SECRETBASE32",
        last_otp_timestamp: 0,
        totp_registered_at: nil,
        active: false
      )
      allow(AdAuthenticator).to receive(:call).and_return(
        AdAuthenticator::Result.new(status: :success)
      )

      described_class.call(username: user.username, password: "MyPassw0rd")

      expect(user.reload.active).to eq(true)
      expect(user.totp_registered_at).to be_present
      expect(user.totp_secret).to eq("BASE32SECRETBASE32")
    end
  end
end

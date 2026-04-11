require "rails_helper"

RSpec.describe RadiusAuthenticationService, type: :service do
  describe ".call" do
    let(:user) { User.create!(username: "nakashima", totp_secret: ROTP::Base32.random_base32, last_otp_timestamp: 0) }

    it "returns failure when the password does not include an otp suffix" do
      result = described_class.call(username: "nakashima", combined_password: "MyPassw0rd")

      expect(result).to be_failure
    end

    it "returns failure when ad authentication fails" do
      allow(AdAuthenticator).to receive(:call).and_return(AdAuthenticator::Result.new(status: :failure))

      result = described_class.call(username: "nakashima", combined_password: "MyPassw0rd123456")

      expect(result).to be_failure
    end

    it "returns failure when the user does not exist" do
      allow(AdAuthenticator).to receive(:call).and_return(AdAuthenticator::Result.new(status: :success))

      result = described_class.call(username: "unknown", combined_password: "MyPassw0rd123456")

      expect(result).to be_failure
    end

    it "returns success when ad and otp verification succeed" do
      allow(AdAuthenticator).to receive(:call).and_return(AdAuthenticator::Result.new(status: :success))
      allow(TotpVerifier).to receive(:call).with(user: user, otp: "123456").and_return(TotpVerifier::Result.new(status: :success))

      result = described_class.call(username: user.username, combined_password: "MyPassw0rd123456")

      expect(result).to be_success
    end

    it "returns failure when otp verification fails" do
      allow(AdAuthenticator).to receive(:call).and_return(AdAuthenticator::Result.new(status: :success))
      allow(TotpVerifier).to receive(:call).with(user: user, otp: "123456").and_return(TotpVerifier::Result.new(status: :failure))

      result = described_class.call(username: user.username, combined_password: "MyPassw0rd123456")

      expect(result).to be_failure
    end
  end
end

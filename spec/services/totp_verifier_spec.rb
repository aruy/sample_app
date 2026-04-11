require "rails_helper"

RSpec.describe TotpVerifier, type: :service do
  include ActiveSupport::Testing::TimeHelpers

  describe ".call" do
    let(:secret) { ROTP::Base32.random_base32 }
    let(:user) { User.create!(username: "nakashima", totp_secret: secret, last_otp_timestamp: 0) }
    let(:totp) { ROTP::TOTP.new(secret) }
    let(:current_time) { Time.zone.parse("2026-04-11 12:00:00 UTC") }
    let(:timestamp) { current_time.to_i }
    let(:otp) { totp.at(timestamp) }

    it "updates the last otp timestamp when the otp is valid" do
      travel_to(current_time) do
        result = described_class.call(user: user, otp: otp)

        expect(result).to be_success
        expect(user.reload.last_otp_timestamp).to eq(timestamp - (timestamp % 30))
      end
    end

    it "returns failure when the otp is invalid" do
      travel_to(current_time) do
        result = described_class.call(user: user, otp: "000000")

        expect(result).not_to be_success
        expect(user.reload.last_otp_timestamp).to eq(0)
      end
    end

    it "rejects replayed otp values" do
      travel_to(current_time) do
        first_result = described_class.call(user: user, otp: otp)
        second_result = described_class.call(user: user.reload, otp: otp)

        expect(first_result).to be_success
        expect(second_result).not_to be_success
      end
    end
  end
end

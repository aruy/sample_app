require "rails_helper"

RSpec.describe AuthSecurityTracker, type: :service do
  describe ".track!" do
    let!(:user) do
      User.create!(
        username: "nakashima",
        totp_secret: "BASE32SECRETBASE32",
        last_otp_timestamp: 0,
        active: true
      )
    end

    it "creates an audit log and increments failed attempts on failure" do
      expect do
        described_class.track!(
          endpoint: "api/v1/auth/radius",
          username: user.username,
          ip_address: "127.0.0.1",
          outcome: :failure,
          detail: "OTP verification failed",
          status_code: 401
        )
      end.to change(AuthAuditLog, :count).by(1)

      expect(user.reload.failed_auth_attempts_count).to eq(1)
      expect(user.last_failed_auth_at).to be_present
    end

    it "resets failed attempts and stores the latest success time on success" do
      user.update!(
        failed_auth_attempts_count: 3,
        last_failed_auth_at: 5.minutes.ago
      )

      described_class.track!(
        endpoint: "api/v1/auth/radius",
        username: user.username,
        ip_address: "127.0.0.1",
        outcome: :success,
        detail: "Authentication succeeded",
        status_code: 200
      )

      expect(user.reload.failed_auth_attempts_count).to eq(0)
      expect(user.last_auth_success_at).to be_present
    end
  end

  describe ".rate_limited?" do
    it "returns true after too many recent failures for the same username" do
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

      expect(
        described_class.rate_limited?(
          endpoint: "api/v1/totp/setup",
          username: "nakashima",
          ip_address: "127.0.0.2"
        )
      ).to eq(true)
    end

    it "returns false when failures are below the threshold" do
      4.times do
        AuthAuditLog.create!(
          endpoint: "api/v1/totp/setup",
          username: "nakashima",
          ip_address: "127.0.0.1",
          outcome: "failure",
          detail: "Authentication failed",
          status_code: 401
        )
      end

      expect(
        described_class.rate_limited?(
          endpoint: "api/v1/totp/setup",
          username: "nakashima",
          ip_address: "127.0.0.1"
        )
      ).to eq(false)
    end
  end
end

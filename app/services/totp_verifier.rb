require "rotp"

class TotpVerifier
  Result = Struct.new(:status, keyword_init: true) do
    def success?
      status == :success
    end

    def service_unavailable?
      status == :service_unavailable
    end
  end

  class << self
    def call(user:, otp:)
      new(user:, otp:).call
    end
  end

  def initialize(user:, otp:)
    @user = user
    @otp = otp
  end

  def call
    User.transaction do
      user.lock!

      timestamp = totp.verify(
        otp,
        after: user.last_otp_timestamp,
        drift_behind: 30,
        drift_ahead: 30
      )

      return failure unless timestamp

      user.update!(last_otp_timestamp: timestamp)
    end

    success
  rescue ActiveRecord::ActiveRecordError
    unavailable
  end

  private

  attr_reader :user, :otp

  def totp
    @totp ||= ROTP::TOTP.new(user.totp_secret)
  end

  def success
    Result.new(status: :success)
  end

  def failure
    Result.new(status: :failure)
  end

  def unavailable
    Result.new(status: :service_unavailable)
  end
end

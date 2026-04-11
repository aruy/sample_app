class RadiusAuthenticationService
  PASSWORD_WITH_OTP_FORMAT = /\A(.*)(\d{6})\z/.freeze

  Result = Struct.new(:status, keyword_init: true) do
    def success?
      status == :success
    end

    def failure?
      status == :failure
    end

    def service_unavailable?
      status == :service_unavailable
    end
  end

  def self.call(username:, combined_password:)
    new(username:, combined_password:).call
  end

  def initialize(username:, combined_password:)
    @username = username
    @combined_password = combined_password
  end

  def call
    ad_password, otp = split_password_and_otp
    return failure unless ad_password && otp

    ad_result = AdAuthenticator.call(username:, password: ad_password)
    return unavailable if ad_result.service_unavailable?
    return failure unless ad_result.success?

    user = User.find_by(username: username)
    return failure unless user&.active?

    verification_result = TotpVerifier.call(user:, otp:)
    return verification_result if verification_result.success? || verification_result.service_unavailable?

    failure
  rescue ActiveRecord::ActiveRecordError
    unavailable
  end

  private

  attr_reader :username, :combined_password

  def split_password_and_otp
    matches = combined_password.match(PASSWORD_WITH_OTP_FORMAT)
    return unless matches

    [ matches[1], matches[2] ]
  end

  def failure
    Result.new(status: :failure)
  end

  def unavailable
    Result.new(status: :service_unavailable)
  end
end

class TotpSetupService
  Result = Struct.new(:status, :data, keyword_init: true) do
    def success?
      status == :success
    end

    def failure?
      status == :failure
    end

    def bad_request?
      status == :bad_request
    end

    def service_unavailable?
      status == :service_unavailable
    end
  end

  class << self
    def call(username:, password:)
      new(username:, password:).call
    end
  end

  def initialize(username:, password:)
    @username = username.to_s
    @password = password.to_s
  end

  def call
    return bad_request if username.blank? || password.blank?

    ad_result = AdAuthenticator.call(username:, password:)
    return unavailable if ad_result.service_unavailable?
    return failure unless ad_result.success?

    user = upsert_user!
    success(
      username: user.username,
      otpauth_uri: user.provisioning_uri,
      issuer: user.totp_issuer
    )
  rescue ActiveRecord::ActiveRecordError
    unavailable
  end

  private

  attr_reader :username, :password

  def upsert_user!
    user = User.find_or_initialize_by(username:)

    if user.totp_secret.blank?
      user.totp_secret = ROTP::Base32.random_base32
      user.totp_registered_at ||= Time.current
    end

    user.totp_registered_at ||= Time.current
    user.active = true
    user.save! if user.changed?
    user
  end

  def success(data)
    Result.new(status: :success, data:)
  end

  def failure
    Result.new(status: :failure)
  end

  def bad_request
    Result.new(status: :bad_request)
  end

  def unavailable
    Result.new(status: :service_unavailable)
  end
end

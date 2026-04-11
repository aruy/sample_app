class User < ApplicationRecord
  validates :username, presence: true, uniqueness: true
  validates :totp_secret, presence: true
  validates :last_otp_timestamp, presence: true
  validates :failed_auth_attempts_count, presence: true
  validates :active, inclusion: { in: [ true, false ] }

  def totp_issuer
    ENV.fetch("TOTP_ISSUER", "RADIUS Auth Backend")
  end

  def totp_label
    "#{totp_issuer}:#{username}"
  end

  def provisioning_uri
    ROTP::TOTP.new(totp_secret, issuer: totp_issuer).provisioning_uri(username)
  end
end

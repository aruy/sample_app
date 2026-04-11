require "net/ldap"

class AdAuthenticator
  Result = Struct.new(:status, keyword_init: true) do
    def success?
      status == :success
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
    @username = username
    @password = password
  end

  def call
    ldap.bind ? success : failure
  rescue KeyError, Net::LDAP::Error, SocketError, OpenSSL::SSL::SSLError, Errno::ECONNREFUSED, Errno::ETIMEDOUT
    unavailable
  end

  private

  attr_reader :username, :password

  def ldap
    @ldap ||= Net::LDAP.new(
      host: ENV.fetch("AD_HOST"),
      port: ENV.fetch("AD_PORT").to_i,
      auth: {
        method: :simple,
        username: "#{username}@#{ENV.fetch('AD_DOMAIN')}",
        password:
      },
      encryption: encryption_options
    )
  end

  def encryption_options
    case encryption_method
    when "simple_tls"
      { method: :simple_tls, tls_options: tls_options }
    when "start_tls"
      { method: :start_tls, tls_options: tls_options }
    else
      { method: :simple_tls, tls_options: tls_options }
    end
  end

  def encryption_method
    ENV["LDAP_ENCRYPTION"].presence || ENV.fetch("AD_ENCRYPTION", "simple_tls")
  end

  def tls_options
    return {} unless verify_cert?

    { verify_mode: OpenSSL::SSL::VERIFY_PEER }
  end

  def verify_cert?
    ActiveModel::Type::Boolean.new.cast(ENV.fetch("LDAP_VERIFY_CERT", true))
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

module ApiRequestSecurity
  extend ActiveSupport::Concern

  RATE_LIMIT_MESSAGE = "Too many attempts. Try again later.".freeze

  private

  def rate_limited_request?(endpoint:, username:)
    return false unless AuthSecurityTracker.rate_limited?(
      endpoint:,
      username: username.to_s,
      ip_address: request.remote_ip.to_s
    )

    AuthSecurityTracker.track!(
      endpoint:,
      username:,
      ip_address: request.remote_ip.to_s,
      outcome: :rate_limited,
      detail: "Blocked by rate limiter",
      status_code: 429
    )
    true
  end

  def track_auth_event(endpoint:, username:, outcome:, detail:, status_code:)
    AuthSecurityTracker.track!(
      endpoint:,
      username:,
      ip_address: request.remote_ip.to_s,
      outcome:,
      detail:,
      status_code:
    )
  end

  def render_rate_limited
    render json: {
      status: "error",
      message: RATE_LIMIT_MESSAGE
    }, status: :too_many_requests
  end
end

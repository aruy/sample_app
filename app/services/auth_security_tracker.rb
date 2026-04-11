class AuthSecurityTracker
  FAILURE_OUTCOMES = %w[bad_request failure invalid_token].freeze
  RATE_LIMIT_WINDOW = 10.minutes
  RATE_LIMIT_MAX_FAILURES = 5

  class << self
    def rate_limited?(endpoint:, username:, ip_address:)
      username.present? && recent_failures(endpoint:, username:).count >= RATE_LIMIT_MAX_FAILURES ||
        recent_failures(endpoint:, ip_address:).count >= RATE_LIMIT_MAX_FAILURES
    end

    def track!(endpoint:, username:, ip_address:, outcome:, detail:, status_code:)
      AuthAuditLog.create!(
        endpoint:,
        username: username.presence,
        ip_address: ip_address.presence || "unknown",
        outcome: outcome.to_s,
        detail: detail.to_s.presence,
        status_code:
      )

      update_user_counters(username:, outcome:)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.warn("Auth security tracking failed: #{e.class}: #{e.message}")
    end

    private

    def recent_failures(endpoint:, username: nil, ip_address: nil)
      scope = AuthAuditLog.where(endpoint:, outcome: FAILURE_OUTCOMES)
                          .where("created_at >= ?", RATE_LIMIT_WINDOW.ago)
      scope = scope.where(username:) if username.present?
      scope = scope.where(ip_address:) if ip_address.present?
      scope
    end

    def update_user_counters(username:, outcome:)
      return if username.blank?

      user = User.find_by(username:)
      return unless user

      case outcome.to_s
      when "success"
        user.update!(
          failed_auth_attempts_count: 0,
          last_auth_success_at: Time.current
        )
      when *FAILURE_OUTCOMES
        user.update!(
          failed_auth_attempts_count: user.failed_auth_attempts_count + 1,
          last_failed_auth_at: Time.current
        )
      end
    end
  end
end

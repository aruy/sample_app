module Api
  module V1
    module Auth
      class RadiusController < ActionController::API
        include ApiRequestSecurity

        rescue_from ActionController::ParameterMissing, with: :render_bad_request
        rescue_from ActiveRecord::ActiveRecordError, with: :render_service_unavailable

        def create
          username = radius_params[:username].to_s
          password = radius_params[:password].to_s
          endpoint = "api/v1/auth/radius"

          unless valid_bearer_token?
            track_auth_event(
              endpoint:,
              username:,
              outcome: :invalid_token,
              detail: "Missing or invalid bearer token",
              status_code: 401
            )
            return render_unauthorized
          end

          return render_rate_limited if rate_limited_request?(endpoint:, username:)

          if username.blank? || password.blank?
            track_auth_event(
              endpoint:,
              username:,
              outcome: :bad_request,
              detail: "Username or password missing",
              status_code: 400
            )
            return render_bad_request
          end

          result = RadiusAuthenticationService.call(username:, combined_password: password)

          if result.success?
            track_auth_event(
              endpoint:,
              username:,
              outcome: :success,
              detail: "RADIUS authentication succeeded",
              status_code: 200
            )
            render json: { status: "success" }, status: :ok
          elsif result.service_unavailable?
            track_auth_event(
              endpoint:,
              username:,
              outcome: :service_unavailable,
              detail: "Authentication service unavailable",
              status_code: 503
            )
            render_service_unavailable
          else
            track_auth_event(
              endpoint:,
              username:,
              outcome: :failure,
              detail: "RADIUS authentication failed",
              status_code: 401
            )
            render_unauthorized
          end
        end

        private

        def radius_params
          params.permit(:username, :password)
        end

        def valid_bearer_token?
          expected_token = ENV["API_BEARER_TOKEN"].to_s
          provided_token = authorization_header.delete_prefix("Bearer ").strip

          return false if expected_token.blank? || provided_token.blank?
          return false unless authorization_header.start_with?("Bearer ")

          ActiveSupport::SecurityUtils.secure_compare(provided_token, expected_token)
        end

        def authorization_header
          request.headers["Authorization"].to_s
        end

        def render_unauthorized(_exception = nil)
          render json: { status: "failure" }, status: :unauthorized
        end

        def render_bad_request(_exception = nil)
          render json: { status: "error" }, status: :bad_request
        end

        def render_service_unavailable(_exception = nil)
          render json: { status: "error" }, status: :service_unavailable
        end
      end
    end
  end
end

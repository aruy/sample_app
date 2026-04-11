module Api
  module V1
    module Auth
      class RadiusController < ActionController::API
        rescue_from ActionController::ParameterMissing, with: :render_bad_request
        rescue_from ActiveRecord::ActiveRecordError, with: :render_service_unavailable

        def create
          return render_unauthorized unless valid_bearer_token?

          username = radius_params[:username].to_s
          password = radius_params[:password].to_s

          return render_bad_request if username.blank? || password.blank?

          result = RadiusAuthenticationService.call(username:, combined_password: password)

          if result.success?
            render json: { status: "success" }, status: :ok
          elsif result.service_unavailable?
            render_service_unavailable
          else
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

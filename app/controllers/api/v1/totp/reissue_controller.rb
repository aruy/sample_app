module Api
  module V1
    module Totp
      class ReissueController < ActionController::API
        include ApiRequestSecurity

        rescue_from ActionController::ParameterMissing, with: :render_bad_request

        def create
          username = reissue_params[:username].to_s
          endpoint = "api/v1/totp/reissue"

          return render_rate_limited if rate_limited_request?(endpoint:, username:)

          result = TotpReissueService.call(
            username:,
            password: reissue_params[:password]
          )

          case result.status
          when :success
            track_auth_event(
              endpoint:,
              username:,
              outcome: :success,
              detail: "TOTP reissue succeeded",
              status_code: 200
            )
            render json: {
              status: "success",
              message: "TOTP secret reissued",
              data: result.data
            }, status: :ok
          when :failure
            track_auth_event(
              endpoint:,
              username:,
              outcome: :failure,
              detail: "AD authentication failed during TOTP reissue",
              status_code: 401
            )
            render json: {
              status: "failure",
              message: "Authentication failed"
            }, status: :unauthorized
          when :bad_request
            track_auth_event(
              endpoint:,
              username:,
              outcome: :bad_request,
              detail: "Username or password missing",
              status_code: 400
            )
            render_bad_request
          else
            track_auth_event(
              endpoint:,
              username:,
              outcome: :service_unavailable,
              detail: "TOTP reissue unavailable",
              status_code: 503
            )
            render_service_unavailable
          end
        end

        private

        def reissue_params
          params.permit(:username, :password)
        end

        def render_bad_request(_exception = nil)
          render json: {
            status: "error",
            message: "Invalid request"
          }, status: :bad_request
        end

        def render_service_unavailable(_exception = nil)
          render json: {
            status: "error",
            message: "Internal error"
          }, status: :service_unavailable
        end
      end
    end
  end
end

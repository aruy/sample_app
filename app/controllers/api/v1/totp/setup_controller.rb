module Api
  module V1
    module Totp
      class SetupController < ActionController::API
        rescue_from ActionController::ParameterMissing, with: :render_bad_request

        def create
          result = TotpSetupService.call(
            username: setup_params[:username],
            password: setup_params[:password]
          )

          case result.status
          when :success
            render json: {
              status: "success",
              message: "TOTP setup initialized",
              data: result.data
            }, status: :ok
          when :failure
            render json: {
              status: "failure",
              message: "Authentication failed"
            }, status: :unauthorized
          when :bad_request
            render_bad_request
          else
            render_service_unavailable
          end
        end

        private

        def setup_params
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

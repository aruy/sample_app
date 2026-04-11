require "rqrcode"

class UsersController < ApplicationController
  before_action :set_user, only: %i[show totp_qr]

  def index
    @users = User.order(:username)
    @recent_auth_events = AuthAuditLog.order(created_at: :desc).limit(10)
    @users_with_failures = @users.select { |user| user.failed_auth_attempts_count.positive? }
  end

  def show
    @qr_svg = qr_svg_for(@user)
    @recent_auth_events = AuthAuditLog.where(username: @user.username).order(created_at: :desc).limit(10)
  end

  def totp_qr
    render body: qr_svg_for(@user), content_type: "image/svg+xml"
  end

  private

  def set_user
    @user = User.find(params[:id])
  end

  def qr_svg_for(user)
    RQRCode::QRCode.new(user.provisioning_uri).as_svg(
      offset: 0,
      color: "111827",
      shape_rendering: "crispEdges",
      module_size: 6,
      standalone: true,
      use_path: true
    )
  end
end

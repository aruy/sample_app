class AuthAuditLog < ApplicationRecord
  validates :endpoint, presence: true
  validates :ip_address, presence: true
  validates :outcome, presence: true
  validates :status_code, presence: true
end

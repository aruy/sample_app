class CreateAuthAuditLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :auth_audit_logs do |t|
      t.string :endpoint, null: false
      t.string :username
      t.string :ip_address, null: false
      t.string :outcome, null: false
      t.string :detail
      t.integer :status_code, null: false

      t.timestamps
    end

    add_index :auth_audit_logs, :created_at
    add_index :auth_audit_logs, :endpoint
    add_index :auth_audit_logs, :username
    add_index :auth_audit_logs, :ip_address
    add_index :auth_audit_logs, %i[endpoint created_at]
  end
end

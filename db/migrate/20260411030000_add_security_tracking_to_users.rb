class AddSecurityTrackingToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.integer :failed_auth_attempts_count, null: false, default: 0
      t.datetime :last_failed_auth_at
      t.datetime :last_auth_success_at
    end
  end
end

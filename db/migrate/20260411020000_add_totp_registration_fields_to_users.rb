class AddTotpRegistrationFieldsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :totp_registered_at, :datetime
    add_column :users, :active, :boolean, null: false, default: true
  end
end

class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :username, null: false
      t.string :totp_secret, null: false
      t.integer :last_otp_timestamp, null: false, default: 0

      t.timestamps
    end

    add_index :users, :username, unique: true
  end
end

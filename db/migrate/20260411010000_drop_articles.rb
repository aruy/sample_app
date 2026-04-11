class DropArticles < ActiveRecord::Migration[8.1]
  def up
    drop_table :articles, if_exists: true
  end

  def down
    create_table :articles do |t|
      t.string :title, null: false
      t.string :summary, null: false
      t.text :body, null: false
      t.string :status, null: false, default: "draft"
      t.date :published_on
      t.boolean :featured, null: false, default: false

      t.timestamps
    end

    add_index :articles, :status
    add_index :articles, :published_on
    add_index :articles, :featured
  end
end

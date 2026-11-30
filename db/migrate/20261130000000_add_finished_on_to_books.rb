class AddFinishedOnToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :finished_on, :date
  end
end

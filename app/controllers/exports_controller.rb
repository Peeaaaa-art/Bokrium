require "csv"

class ExportsController < ApplicationController
  before_action :authenticate_user!

  def books
    export = BookCsvExport.new(current_user)
    csv_data = CSV.generate(headers: true) do |csv|
      csv << BookCsvExport::HEADERS
      current_user.books.includes(:user_tags, :memos).order(:created_at).each { |book| csv << export.row(book) }
    end

    send_data csv_data, filename: "bokrium_books_#{Date.current}.csv", type: "text/csv"
  end
end

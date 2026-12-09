require "csv"

class BookCsvExport
  HEADERS = %w[title author isbn publisher page price status tags memos].freeze

  def initialize(user)
    @user = user
  end

  def row(book, tags: book.user_tags, memos: book.memos)
    tags = tags.select { |tag| tag.user_id == @user.id }.sort_by(&:id).map(&:name).join(",")
    memos = memos.select { |memo| memo.user_id == @user.id }.sort_by { |memo| [ memo.created_at, memo.id ] }.map(&:content).join("\n---\n")
    [ book.title, book.author, book.isbn, book.publisher, book.page, book.price, book.status, tags, memos ]
  end

  def self.safe_cell(value)
    # Treat potentially active spreadsheet formulas as literal text.
    value.is_a?(String) && value.match?(/\A[\s\uFEFF]*[=+\-@]/) ? "'#{value}" : value
  end
end

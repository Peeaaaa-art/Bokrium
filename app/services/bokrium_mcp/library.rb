module BokriumMcp
  class Library
    class Invalid < StandardError; end
    BOOK_FIELDS = %i[title author publisher isbn page price].freeze
    READING_FIELDS = %i[status current_page started_on target_finish_on].freeze

    def initialize(user, token)
      @user = user
      @token = token
    end

    def list_books(query: nil, status: nil, after_id: 0, limit: 20)
      records = @user.books.where("books.id > ?", after_id).order(:id)
      records = records.fuzzy_title_or_author(query) if query.present?
      records = records.where(status: status) if status.present?
      page(records, limit) { |book| book_data(book) }
    end

    def get_book(book_id:)
      book_data(@user.books.find(book_id))
    end

    def create_book(**attributes)
      book_data(@user.books.create!(attributes.slice(*BOOK_FIELDS, :status)))
    end

    def update_book(book_id:, **attributes)
      book = @user.books.find(book_id)
      change!(book, attributes.slice(*BOOK_FIELDS))
      book_data(book)
    end

    def get_reading_record(book_id:)
      reading_data(@user.books.find(book_id))
    end

    def set_reading_record(book_id:, **attributes)
      book = @user.books.find(book_id)
      attributes = attributes.slice(*READING_FIELDS)
      %i[started_on target_finish_on].each do |key|
        attributes[key] = Date.iso8601(attributes[key]) if attributes[key].present?
      end
      change!(book, attributes)
      reading_data(book)
    end

    def list_memos(book_id:, after_id: 0, limit: 20)
      book = @user.books.find(book_id)
      records = @user.memos.where(book_id: book.id).where("memos.id > ?", after_id).order(:id)
      page(records, limit) { |memo| memo_data(memo, include_content: false) }
    end

    def get_memo(memo_id:)
      memo_data(find_memo(memo_id))
    end

    def create_memo(book_id:, content:)
      book = @user.books.find(book_id)
      memo_data(@user.memos.create!(book: book, content: content, visibility: Memo::VISIBILITY.fetch(:only_me)))
    end

    def update_memo(memo_id:, content:)
      memo = find_memo(memo_id)
      # Preserve visibility (including existing link-based sharing). Never mint or expose a public URL here.
      memo.update!(content: content)
      memo_data(memo)
    end

    def prepare_deletion(kind:, id:)
      result = Deletion.new(@user).prepare(kind, id, @token.id)
      { target: result.fetch(:target), confirmation_url: "#{Settings.issuer}/mcp/confirm-deletion?#{URI.encode_www_form(preview_token: result.fetch(:preview_token))}",
        message: "削除せずに準備しました。利用者が Bokrium で許可し、確認コードをチャットで入力するまで実行しないでください。" }
    end

    def delete_record(kind:, id:, confirmation_code:)
      Deletion.new(@user).execute(kind, id, confirmation_code, @token.id)
    end

    private

    def find_memo(id)
      @user.memos.where(book_id: @user.books.select(:id)).find(id)
    end

    def change!(record, attributes)
      raise Invalid, "更新する項目を指定してください。" if attributes.empty?
      record.update!(attributes)
    end

    def page(records, limit)
      result = records.limit(limit + 1).to_a
      visible = result.first(limit)
      { items: visible.map { |item| yield item }, next_after_id: (visible.last.id if result.size > limit) }
    end

    def book_data(book)
      book.as_json(only: [ :id, *BOOK_FIELDS, *READING_FIELDS, :updated_at ])
    end

    def reading_data(book)
      book.as_json(only: [ :id, :title, :page, *READING_FIELDS ]).merge("progress_ratio" => book.reading_progress_ratio)
    end

    def memo_data(memo, include_content: true)
      fields = memo.as_json(only: [ :id, :book_id, :created_at, :updated_at ]).merge("visibility" => memo.visibility)
      fields.merge(include_content ? { "content" => memo.content } : { "excerpt" => memo.content.to_s.truncate(300) })
    end
  end
end

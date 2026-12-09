module BokriumMcp
  class Library
    class Invalid < StandardError; end
    BOOK_FIELDS = %i[title author publisher isbn page price].freeze
    READING_FIELDS = %i[status current_page started_on target_finish_on finished_on].freeze

    def initialize(user, token)
      @user = user
      @token = token
    end

    def list_books(query: nil, status: nil, tag_id: nil, tag_ids: [], memo_visibility: nil, sort: nil, page: nil, after_id: 0, limit: 20)
      records = @user.books.all
      records = records.fuzzy_title_or_author(query) if query.present?
      records = records.where(status: status) if status.present?
      ids = ([ tag_id ] + tag_ids).compact.uniq
      if ids.any?
        tags = @user.user_tags.where(id: ids)
        raise ActiveRecord::RecordNotFound unless tags.count == ids.length
        records = records.where(id: BookTagAssignment.where(user_id: @user.id, user_tag_id: tags.select(:id)).select(:book_id))
      end
      if memo_visibility
        records = records.where(id: owned_memos.where(visibility: Memo::VISIBILITY.fetch(memo_visibility.to_sym)).select(:book_id))
      end
      if sort || page
        raise Invalid, "並び順・ページ指定と after_id は併用できません。" if after_id.positive?
        records = sorted_books(records, sort || "newest")
        numbered_page(records, page || 1, limit) { |book| book_data(book) }
      else
        page(records.where("books.id > ?", after_id).order(:id), limit) { |book| book_data(book) }
      end
    end

    def search_books_by_title_or_author(query:, type: "title", engine: "rakuten", page: 1)
      CatalogCandidates.new(@user, @token).search(query: query, type: type, engine: engine, page: page)
    end

    def register_book_from_search(candidate_token:, status: "want_to_read")
      candidate = CatalogCandidates.new(@user, @token).selected(candidate_token)
      book_data(@user.books.create!(candidate.slice(*BOOK_FIELDS, :book_cover).merge(status: status)))
    end

    def get_book_cover(book_id:)
      book = @user.books.find(book_id)
      url = if book.book_cover_s3.attached?
        book.bokrium_cover_url if book.book_cover_s3.blob.service_name == "cloudflare_r2"
      else
        public_cover_url(book.book_cover)
      end
      { book_id: book.id, has_cover: book.cover_image?, cover_url: url }
    end

    def list_reading_plan(page: 1, limit: 20)
      numbered_page(@user.books.reading.by_reading_deadline.order(:id), page, limit) { |book| reading_data(book) }
    end

    def search_memos(query:, book_id: nil, visibility: nil, page: 1, limit: 20)
      raise Invalid, "検索語を指定してください。" if query.strip.blank?
      records = owned_memos
      records = records.where(book_id: @user.books.find(book_id).id) if book_id
      records = records.where(visibility: Memo::VISIBILITY.fetch(visibility.to_sym)) if visibility
      numbered_page(records.search_by_content(query.strip).includes(:book), page, limit) { |memo| review_memo_data(memo) }
    end

    def random_memos(count: 1, book_id: nil)
      records = owned_memos
      records = records.where(book_id: @user.books.find(book_id).id) if book_id
      { items: records.random_9.limit(count).includes(:book).map { |memo| review_memo_data(memo) } }
    end

    def export_books_csv(after_id: 0, limit: 10)
      exporter = BookCsvExport.new(@user)
      csv = CSV.generate_line(BookCsvExport::HEADERS)
      books = @user.books.where("id > ?", after_id).order(:id).limit(limit + 1).to_a
      exported = []
      books.first(limit).each do |book|
        memos = owned_memos.where(book_id: book.id)
        tags = book.user_tags.where(user_id: @user.id)
        bytes = memos.sum(Arel.sql("octet_length(content)")) + memos.count * 5 + tags.sum(Arel.sql("octet_length(name)")) + tags.count
        if bytes > 100_000
          raise Invalid, "1冊のタグ・メモが出力上限を超えています。WebのCSV出力を利用してください。" if exported.empty?
          break
        end
        row = CSV.generate_line(exporter.row(book, tags: tags, memos: memos).map { |value| BookCsvExport.safe_cell(value) })
        if csv.bytesize + row.bytesize > 200_000
          raise Invalid, "1冊のデータが出力上限を超えています。WebのCSV出力を利用してください。" if exported.empty?
          break
        end
        csv << row
        exported << book.id
      end
      { filename: "bokrium_books_#{Date.current}.csv", csv: csv, count: exported.size,
        next_after_id: (exported.last if books.size > exported.size) }
    end

    def prepare_memo_sharing(memo_id:, visibility:)
      result = MemoSharing.new(@user).prepare(memo_id, visibility, @token.id)
      { target: result.fetch(:target), confirmation_url: "#{Settings.issuer}/mcp/confirm-sharing?#{URI.encode_www_form(preview_token: result.fetch(:preview_token))}",
        message: "共有設定は変更していません。利用者がBokriumで確認・許可してから実行してください。" }
    end

    def set_memo_visibility(memo_id:, visibility:, confirmation_code:)
      MemoSharing.new(@user).execute(memo_id, visibility, confirmation_code, @token.id)
    end

    def get_book(book_id:)
      book_data(@user.books.find(book_id))
    end

    def create_book(**attributes)
      book_data(@user.books.create!(attributes.slice(*BOOK_FIELDS, :status)))
    end

    def search_books_by_isbn(isbn:)
      IsbnCandidates.new(@user, @token).search(isbn)
    end

    def register_book_from_isbn(candidate_token:, status: "want_to_read")
      candidate = IsbnCandidates.new(@user, @token).selected(candidate_token)
      book_data(@user.books.create!(candidate.slice(*BOOK_FIELDS, :book_cover).merge(status: status)))
    end

    def list_tags(book_id: nil, after_id: 0, limit: 20)
      tags = @user.user_tags.where("user_tags.id > ?", after_id).order(:id)
      if book_id
        book = @user.books.find(book_id)
        tags = tags.where(id: book.book_tag_assignments.where(user_id: @user.id).select(:user_tag_id))
      end
      page(tags, limit) { |tag| tag_data(tag) }
    end

    def create_tag(name:, color: "#6c757d")
      tag_data(@user.user_tags.create!(name: name, color: validated_color(color)))
    end

    def update_tag(tag_id:, **attributes)
      tag = @user.user_tags.find(tag_id)
      fields = attributes.slice(:name, :color)
      fields[:color] = validated_color(fields[:color]) if fields.key?(:color)
      change!(tag, fields)
      tag_data(tag)
    end

    def set_book_tag(book_id:, tag_id:, assigned:)
      book = @user.books.find(book_id)
      tag = @user.user_tags.find(tag_id)
      unless BookTagToggleService.new(book: book, user: @user, tag_id: tag.id, assigned: assigned).call
        raise Invalid, "タグの割り当てを更新できませんでした。"
      end
      { book_id: book.id, tag: tag_data(tag), assigned: assigned }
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
      %i[started_on target_finish_on finished_on].each do |key|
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

    def owned_memos
      @user.memos.where(book_id: @user.books.select(:id))
    end

    def review_memo_data(memo)
      memo_data(memo, include_content: false).merge("book_title" => memo.book.title)
    end

    def sorted_books(records, sort)
      if sort == "latest_memo"
        # Only the authenticated user's own memo timestamps affect the order.
        latest = owned_memos.where("memos.book_id = books.id").select("MAX(memos.updated_at)")
        records.order(Arel.sql("(#{latest.to_sql}) DESC NULLS LAST")).order(:id)
      else
        BooksQuery.new(records, params: { sort: sort }, current_user: @user).call.order(:id)
      end
    end

    def numbered_page(records, number, limit)
      result = records.offset((number - 1) * limit).limit(limit + 1).to_a
      { items: result.first(limit).map { |item| yield item }, next_page: (number + 1 if result.size > limit && number < 1000) }
    end

    def public_cover_url(value)
      return unless value.is_a?(String) && value.bytesize <= 2048
      uri = URI.parse(value)
      value if uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? && uri.port == 443
    rescue URI::InvalidURIError
      nil
    end

    def find_memo(id)
      @user.memos.where(book_id: @user.books.select(:id)).find(id)
    end

    def change!(record, attributes)
      raise Invalid, "更新する項目を指定してください。" if attributes.empty?
      record.with_lock { record.update!(attributes) }
    end

    def page(records, limit)
      result = records.limit(limit + 1).to_a
      visible = result.first(limit)
      { items: visible.map { |item| yield item }, next_after_id: (visible.last.id if result.size > limit) }
    end

    def book_data(book)
      book.as_json(only: [ :id, *BOOK_FIELDS, *READING_FIELDS, :updated_at ]).merge("progress_ratio" => book.reading_progress_ratio)
    end

    def reading_data(book)
      book.as_json(only: [ :id, :title, :page, *READING_FIELDS ]).merge("progress_ratio" => book.reading_progress_ratio,
        "pages_remaining" => book.pages_remaining, "days_remaining" => book.days_remaining,
        "required_daily_pages" => book.required_daily_pages, "schedule_status" => book.reading_schedule_status)
    end

    def tag_data(tag)
      tag.as_json(only: [ :id, :name, :color ])
    end

    def validated_color(color)
      return nil if color.nil?
      raise Invalid, "色は #RRGGBB 形式で指定してください。" unless color.match?(/\A#[0-9a-fA-F]{6}\z/)
      color
    end

    def memo_data(memo, include_content: true)
      fields = memo.as_json(only: [ :id, :book_id, :created_at, :updated_at ]).merge("visibility" => memo.visibility)
      fields.merge(include_content ? { "content" => memo.content } : { "excerpt" => memo.content.to_s.truncate(300) })
    end
  end
end

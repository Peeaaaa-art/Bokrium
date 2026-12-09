module BokriumMcp
  # Shares the ISBN candidate signing, metadata validation and search quota.
  class CatalogCandidates < IsbnCandidates
    def search(query:, type:, engine:, page:)
      query = query.strip
      raise Invalid, "検索語を指定してください。" if query.blank?
      raise Invalid, "検索条件が不正です。" unless %w[title author].include?(type) && %w[rakuten google].include?(engine) && page.between?(1, 10)

      limit_search!
      result = if engine == "rakuten"
        BookApis::RakutenService.search_by_title_or_author(type: type, query: query, page: page, hits: 30)
      else
        prefix = type == "title" ? "intitle" : "inauthor"
        BookApis::GoogleBooksService.fetch_by_title_or_author("#{prefix}:#{query}", page)
      end
      candidates = Array(result[:items]).first(30).filter_map do |entry|
        next unless entry.is_a?(Hash) && entry[:title].present?
        signed_candidate(entry, catalog_isbn(entry[:isbn]))
      end
      total = result[:total_count].to_i.clamp(0, 300)
      { candidates: candidates, page: page, total_count: total, next_page: (page + 1 if page < 10 && page * 30 < total),
        message: "未登録の検索候補です。利用者が選択した候補だけ登録してください。" }
    end

    private

    def purpose = :mcp_catalog_candidate

    def catalog_isbn(isbn)
      normalize(isbn) if isbn.present?
    rescue Invalid
      nil
    end
  end
end

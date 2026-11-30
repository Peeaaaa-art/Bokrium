module BookApis
  # The Web ISBN search and MCP use exactly the same providers, merge order and cache.
  class IsbnLookup
    APIS = [ OpenBdService, RakutenService, GoogleBooksService, NdlService ].freeze

    def self.fetch(isbn)
      cache_key = "book_info/v1/#{isbn}"
      cached = Rails.cache.read(cache_key)
      return cached if cached.present?

      result = {}
      APIS.each do |api|
        data = api.fetch(isbn)
        next unless data

        data.compact.each do |key, value|
          result[key] = value if result[key].blank?
        end
        break if complete?(result)
      end

      result = result.presence
      Rails.cache.write(cache_key, result, expires_in: 30.days) if result
      result
    end

    def self.complete?(data)
      data.values_at(:title, :author, :publisher, :book_cover).all?(&:present?)
    end
    private_class_method :complete?
  end
end

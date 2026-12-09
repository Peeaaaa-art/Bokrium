module BokriumMcp
  class IsbnCandidates
    class Invalid < StandardError; end
    TTL = 10.minutes
    USER_LIMIT = 10
    GLOBAL_LIMIT = 30

    def initialize(user, token)
      @user = user
      @token = token
    end

    def search(isbn)
      normalized = normalize(isbn)
      limit_search!
      data = BookApis::IsbnLookup.fetch(normalized)
      return { isbn: normalized, candidates: [] } unless data&.dig(:title).present?
      # Do not silently register a different edition if a provider returns another ISBN.
      return { isbn: normalized, candidates: [] } if data[:isbn].present? && normalize(data[:isbn]) != normalized

      { isbn: normalized, candidates: [ signed_candidate(data, normalized) ],
        message: "検索結果です。まだ登録されていません。利用者が候補を選んでから登録してください。" }
    end

    def selected(candidate_token)
      data = verifier.verified(candidate_token, purpose: purpose)
      unless data && data.values_at("user_id", "token_id") == [ @user.id, @token.id ]
        raise Invalid, "候補が無効か期限切れです。書籍を再検索してください。"
      end
      data.fetch("book").symbolize_keys
    end

    private

    def purpose = :mcp_isbn_candidate

    def signed_candidate(data, isbn)
      candidate = {
        title: data[:title].to_s.first(100), author: data[:author].presence&.to_s&.first(100),
        publisher: data[:publisher].presence&.to_s&.first(50), isbn: isbn,
        page: bounded_integer(data[:page], 50_560), price: bounded_integer(data[:price], 1_000_000),
        book_cover: cover_url(data[:book_cover])
      }
      signed = verifier.generate({ "user_id" => @user.id, "token_id" => @token.id, "book" => candidate.stringify_keys },
        purpose: purpose, expires_in: TTL)
      candidate.merge(candidate_token: signed)
    end

    def normalize(isbn)
      unless isbn.is_a?(String) && isbn.match?(/\A[0-9Xx\s-]{1,32}\z/)
        raise Invalid, "有効な ISBN-10 または ISBN-13 を指定してください。"
      end
      value = IsbnCheck::IsbnService.normalize_validate_and_convert(isbn)
      raise Invalid, "有効な ISBN-10 または ISBN-13 を指定してください。" unless value.match?(/\A(?:978|979)\d{10}\z/)
      value
    rescue IsbnCheck::IsbnService::InvalidIsbnError
      raise Invalid, "有効な ISBN-10 または ISBN-13 を指定してください。"
    end

    def limit_search!
      # A connection may be replaced/refreshed, so the quota is per user, plus a shared
      # ceiling. No caller-supplied URL or provider can be used to reach other services.
      user_count = Rails.cache.increment("mcp/isbn/user/#{@user.id}", 1, expires_in: 1.minute)
      global_count = Rails.cache.increment("mcp/isbn/global", 1, expires_in: 1.minute) if user_count && user_count <= USER_LIMIT
      unless global_count && global_count <= GLOBAL_LIMIT
        raise Invalid, "書籍検索の上限に達しました。時間をおいて再試行してください。"
      end
    end

    def verifier
      Rails.application.message_verifier("bokrium_mcp_isbn_candidate")
    end

    def bounded_integer(value, max)
      number = Integer(value, exception: false)
      number if number && number.between?(0, max)
    end

    # Preserve the existing Web search cover metadata only if it is an HTTPS URL.
    # The MCP server does not download it or accept an arbitrary image URL from the caller.
    def cover_url(value)
      return unless value.is_a?(String) && value.bytesize <= 2048
      uri = URI.parse(value)
      value if uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? && uri.port == 443
    rescue URI::InvalidURIError
      nil
    end
  end
end

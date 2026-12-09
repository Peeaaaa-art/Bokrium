module BokriumMcp
  class MemoSharing
    class Invalid < StandardError; end
    TTL = 5.minutes

    def initialize(user)
      @user = user
    end

    def prepare(memo_id, visibility, token_id)
      memo = find(memo_id)
      data = payload(memo, visibility, token_id)
      { preview_token: verifier.generate(data, purpose: :preview, expires_in: TTL), target: summary(memo, visibility).except(:content) }
    end

    def preview(preview_token)
      data, memo = validate(preview_token)
      summary(memo, data.fetch("visibility"))
    end

    def approve(preview_token)
      data, = validate(preview_token)
      verifier.generate(data, purpose: :approved, expires_in: TTL)
    end

    def execute(memo_id, visibility, confirmation_code, token_id)
      data = verifier.verified(confirmation_code, purpose: :approved)
      raise Invalid unless data && data.values_at("memo_id", "visibility", "user_id", "token_id") == [ memo_id, visibility, @user.id, token_id ]
      memo = find(memo_id)
      memo.with_lock do
        raise Invalid unless data == payload(memo, visibility, token_id)
        memo.update!(visibility: Memo::VISIBILITY.fetch(visibility.to_sym))
        # Invalidate approvals even when the visibility was already the requested state.
        memo.touch
        result = { memo_id: memo.id, visibility: memo.visibility }
        result[:share_url] = "#{Settings.issuer}#{Rails.application.routes.url_helpers.public_bookshelf_path(memo.public_token)}" if memo.shared?
        result
      end
    end

    private

    def find(id)
      @user.memos.where(book_id: @user.books.select(:id)).find(id)
    end

    def verifier = Rails.application.message_verifier("bokrium_mcp_memo_sharing")

    def validate(preview_token)
      data = verifier.verified(preview_token.to_s, purpose: :preview)
      raise Invalid unless data && data["user_id"] == @user.id
      token = Doorkeeper::AccessToken.find_by(id: data["token_id"], resource_owner_id: @user.id, resource: Settings.resource)
      raise Invalid unless token&.accessible? && token.scopes.include?("bokrium:write")
      memo = find(data.fetch("memo_id"))
      raise Invalid unless data == payload(memo, data.fetch("visibility"), token.id)
      [ data, memo ]
    end

    def payload(memo, visibility, token_id)
      raise Invalid unless Memo::VISIBILITY.key?(visibility.to_sym)
      { "memo_id" => memo.id, "visibility" => visibility, "user_id" => @user.id, "token_id" => token_id,
        "fingerprint" => Digest::SHA256.hexdigest([ memo.updated_at.iso8601(6), memo.content, memo.visibility, memo.public_token ].to_json) }
    end

    def summary(memo, visibility)
      { book_title: memo.book.title, memo_id: memo.id, content: memo.content, current_visibility: memo.visibility, requested_visibility: visibility }
    end
  end
end

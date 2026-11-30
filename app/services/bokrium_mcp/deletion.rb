module BokriumMcp
  class Deletion
    class Invalid < StandardError; end
    KINDS = %w[book memo reading_record tag].freeze
    TTL = 5.minutes

    def initialize(user)
      @user = user
    end

    def prepare(kind, id, access_token_id)
      record = find(kind, id)
      data = payload(kind, record, access_token_id)
      { preview_token: verifier.generate(data, purpose: :mcp_deletion_preview, expires_in: TTL),
        target: summary(kind, record) }
    end

    def preview(preview_token)
      data, record = validate(preview_token, :mcp_deletion_preview)
      [ data, summary(data.fetch("kind"), record) ]
    end

    def approve(preview_token)
      data, _record = validate(preview_token, :mcp_deletion_preview)
      verifier.generate(data, purpose: :mcp_deletion_approved, expires_in: TTL)
    end

    def execute(kind, id, confirmation_code, access_token_id)
      data = verifier.verified(confirmation_code, purpose: :mcp_deletion_approved)
      raise Invalid unless data && data.values_at("kind", "id", "user_id", "access_token_id") == [ kind, id, @user.id, access_token_id ]

      record = find(kind, id)
      record.with_lock do
        # Prevent associated edits during the final check and cascade.
        if kind == "book"
          [ record.memos, record.images, record.handwritten_notes, record.book_tag_assignments ].each { |relation| relation.lock.load }
        elsif kind == "tag"
          record.book_tag_assignments.lock.load
        end
        raise Invalid unless data == payload(kind, record, access_token_id)
        if kind == "reading_record"
          record.update!(status: :want_to_read, current_page: nil, started_on: nil, target_finish_on: nil, finished_on: nil)
        else
          record.destroy!
        end
      end
      { id: id, kind: kind, deleted: true }
    end

    private

    def verifier
      Rails.application.message_verifier("bokrium_mcp_deletion")
    end

    def find(kind, id)
      case kind
      when "book", "reading_record"
        @user.books.find(id)
      when "tag"
        @user.user_tags.find(id)
      when "memo"
        @user.memos.where(book_id: @user.books.select(:id)).find(id)
      else
        raise Invalid
      end
    end

    def validate(token, purpose)
      data = verifier.verified(token.to_s, purpose: purpose)
      raise Invalid unless data && data["user_id"] == @user.id
      # The connection must still be active when a person approves a deletion.
      access = Doorkeeper::AccessToken.find_by(id: data["access_token_id"], resource_owner_id: @user.id, resource: Settings.resource)
      raise Invalid unless access&.accessible? && access.scopes.include?("bokrium:delete")
      record = find(data.fetch("kind"), data.fetch("id"))
      raise Invalid unless data == payload(data.fetch("kind"), record, access.id)
      [ data, record ]
    end

    def payload(kind, record, access_token_id)
      # State changes invalidate an earlier approval. Include cascade details for a book.
      snapshot = [ record.updated_at.iso8601(6), summary(kind, record) ]
      if kind == "book"
        [ record.memos, record.images, record.handwritten_notes, record.book_tag_assignments ].each do |relation|
          snapshot << relation.order(:id).pluck(:id, :updated_at)
        end
        snapshot << record.book_cover_s3_attachment&.id
      elsif kind == "tag"
        snapshot << record.book_tag_assignments.order(:id).pluck(:id, :updated_at)
      end
      { "kind" => kind, "id" => record.id, "user_id" => @user.id, "access_token_id" => access_token_id,
        "fingerprint" => Digest::SHA256.hexdigest(snapshot.to_json) }
    end

    def summary(kind, record)
      if kind == "memo"
        { kind: kind, id: record.id, book_id: record.book_id, content: record.content.to_s.truncate(150) }
      elsif kind == "reading_record"
        { kind: kind, id: record.id, title: record.title, status: record.status, current_page: record.current_page,
          started_on: record.started_on, target_finish_on: record.target_finish_on, finished_on: record.finished_on }
      elsif kind == "tag"
        assignments = record.book_tag_assignments
        raise Invalid if assignments.where.not(user_id: @user.id).exists? ||
          assignments.where.not(book_id: @user.books.select(:id)).exists?
        { kind: kind, id: record.id, name: record.name, books: assignments.count }
      else
        # Do not cascade into another user's data, even if an inconsistent legacy association exists.
        raise Invalid if record.memos.where.not(user_id: @user.id).exists? ||
          record.handwritten_notes.where.not(user_id: @user.id).exists? ||
          record.book_tag_assignments.where.not(user_id: @user.id).exists?
        { kind: kind, id: record.id, title: record.title, memos: record.memos.count,
          images: record.images.count, handwritten_notes: record.handwritten_notes.count,
          tags: record.book_tag_assignments.count, cover: record.book_cover_s3.attached? }
      end
    end
  end
end

# frozen_string_literal: true

class BookTagToggleService
  attr_reader :book, :user, :tag_id, :flash

  def initialize(book:, user:, tag_id:, flash: {}, assigned: nil)
    @book = book
    @user = user
    @tag_id = tag_id.to_i
    @flash = flash
    @assigned = assigned
  end

  def call
    raise ActiveRecord::RecordNotFound unless book.user_id == user.id
    tag = user.user_tags.find(tag_id)

    tag.with_lock do
      book.with_lock do
        assignment = book.book_tag_assignments.find_by(user_tag_id: tag.id, user_id: user.id)
        desired = @assigned.nil? ? assignment.nil? : @assigned

        if assignment && !desired
          assignment.destroy!
          flash[:info] = "タグ「#{tag.name}」を解除しました"
        elsif !assignment && desired
          book.book_tag_assignments.create!(user_tag_id: tag.id, user_id: user.id)
          flash[:info] = "タグ「#{tag.name}」を追加しました"
        end
      end
    end

    true
  rescue ActiveRecord::RecordNotFound, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed => e
    flash[:danger] = "タグ操作中にエラーが発生しました: #{e.message}"
    false
  end
end

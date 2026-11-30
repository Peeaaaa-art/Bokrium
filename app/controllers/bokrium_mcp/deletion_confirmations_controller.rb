module BokriumMcp
  class DeletionConfirmationsController < ApplicationController
    before_action :authenticate_user!
    before_action { head :not_found unless Settings.issuer }
    before_action :private_response
    rescue_from Deletion::Invalid, ActiveRecord::RecordNotFound, with: :invalid_request

    def show
      @preview_token = params[:preview_token]
      _data, @target = deletion.preview(@preview_token)
      render layout: false
    end

    def create
      @confirmation_code = deletion.approve(params[:preview_token])
      render layout: false
    end

    private

    def deletion = Deletion.new(current_user)

    def private_response
      response.headers["Cache-Control"] = "no-store"
      response.headers["Referrer-Policy"] = "same-origin"
    end

    def invalid_request
      render plain: "確認リンクが無効か期限切れです。ChatGPT からもう一度削除を準備してください。", status: :unprocessable_content
    end
  end
end

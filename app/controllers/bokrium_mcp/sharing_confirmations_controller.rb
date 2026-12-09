module BokriumMcp
  class SharingConfirmationsController < ApplicationController
    before_action :authenticate_user!
    before_action { head :not_found unless Settings.issuer }
    before_action :private_response
    rescue_from MemoSharing::Invalid, ActiveRecord::RecordNotFound, with: :invalid_request

    def show
      @preview_token = params[:preview_token]
      @target = sharing.preview(@preview_token)
      render layout: false
    end

    def create
      @confirmation_code = sharing.approve(params[:preview_token])
      render layout: false
    end

    private

    def sharing = MemoSharing.new(current_user)

    def private_response
      response.headers["Cache-Control"] = "no-store"
      response.headers["Referrer-Policy"] = "same-origin"
    end

    def invalid_request
      render plain: "確認リンクが無効か期限切れです。もう一度共有設定を準備してください。", status: :unprocessable_content
    end
  end
end

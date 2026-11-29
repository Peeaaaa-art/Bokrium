# frozen_string_literal: true

require "rails_helper"

RSpec.describe "メモモーダル（書籍詳細→メモクリック→編集→保存 / もっと書く→新規作成→保存）", type: :system do
  let(:user) { create(:user) }
  let(:book) { create(:book, user: user) }
  let(:memo) { create(:memo, book: book, user: user, content: "<p>既存のメモ</p>") }
  let(:unique_suffix) { SecureRandom.hex(4) }
  let(:appended_text) { " E2E_#{unique_suffix}" }

  before do
    driven_by :playwright_chrome_headless
    block_remote_visual_assets
    sign_in user
  end

  context "既存メモの編集" do
    before { memo }

    it "書式の切り替えと選択移動にツールバーのactive表示が追従する" do
      # Wait for Bootstrap to finish the modal transition and activate its focus trap.
      # A DOM selection made before `shown.bs.modal` can be replaced by autofocus.
      memo.update!(content: "<p><strong>太字</strong></p><p>通常</p>")
      visit book_path(book)
      page.execute_script(<<~JS)
        const modal = document.getElementById("memoEditModal");
        modal.addEventListener("shown.bs.modal", () => { modal.dataset.systemShown = "true"; }, { once: true });
      JS
      find("[id='memo_#{memo.id}'] .memo-body", wait: 10).click
      expect(page).to have_selector("#memoEditModal.show[data-system-shown='true']", wait: 10)
      editor_selector = "#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']"
      editor = find(editor_selector, wait: 10, match: :first)

      select_paragraph = lambda do |text|
        # Select the exact visible paragraph using real browser input, so ProseMirror
        # receives and processes the selection rather than a synthetic DOM event.
        find("#{editor_selector} p", text: text, exact_text: true).click
        page.driver.with_playwright_page do |browser_page|
          browser_page.keyboard.press("Home")
          browser_page.keyboard.press("Shift+End")
        end
        expect(page.evaluate_script("window.getSelection().toString()")).to eq(text)
      end

      select_paragraph.call("太字")

      expect(page).to have_selector(".bubble-menu button.active", text: "B", exact_text: true)
      find(".bubble-menu button", text: "B", exact_text: true).click
      expect(editor).not_to have_selector("strong")
      expect(page).to have_selector(".bubble-menu button:not(.active)", text: "B", exact_text: true)
      find(".bubble-menu button", text: "B", exact_text: true).click
      expect(editor).to have_selector("strong", text: "太字")
      expect(page).to have_selector(".bubble-menu button.active", text: "B", exact_text: true)

      select_paragraph.call("通常")
      expect(page).to have_selector(".bubble-menu button:not(.active)", text: "B", exact_text: true)
      select_paragraph.call("太字")
      expect(page).to have_selector(".bubble-menu button.active", text: "B", exact_text: true)
    end

    it "書籍詳細でメモをクリックしてモーダルを開き、文章を追記して保存するとDBに反映される" do
      visit book_path(book)

      # メモカードをクリック（ドロップダウン等を避けて本文エリアをクリック）
      expect(page).to have_selector("[id='memo_#{memo.id}']", wait: 10)
      find("[id='memo_#{memo.id}'] .memo-body").click

      # モーダルが開くまで待機
      expect(page).to have_selector("#memoEditModal.show", wait: 10)

      # モーダル内の編集エリア（#rich-editor-root 内の ProseMirror に限定し、複数なら先頭を採用）
      editor = find("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']", wait: 10, match: :first)
      editor.click
      editor.send_keys(appended_text)

      # 保存ボタンをクリック（RichEditor が update で有効化するまで待つ）
      find("#memoEditModal button[title='保存']:not([disabled])", wait: 10).click

      # リダイレクトで書籍詳細に戻るまで待機
      expect(page).to(have_current_path(book_path(book), wait: 10), -> { "current: #{page.current_path}" })
      expect(page).not_to have_selector("#memoEditModal.show", wait: 5)

      # DB に保存されていることを確認
      expect(memo.reload.content).to include(unique_suffix)
    end
  end

  context "新規メモ作成" do
    it "「もっと書く」からメモモーダルを開き、入力して保存するとDBに1件増えcontentに文字列が含まれる" do
      visit book_path(book)

      # 「もっと書く」ボタンをクリックしてモーダルを開く
      expect(page).to have_button("もっと書く", wait: 10)
      click_on "もっと書く"

      # モーダルが開くまで待機
      expect(page).to have_selector("#memoEditModal.show", wait: 10)

      # モーダル内の TipTap エディタに一意の文字列を入力
      new_content_suffix = SecureRandom.hex(4)
      new_content = "新規メモ E2E_#{new_content_suffix}"
      editor = find("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']", wait: 10, match: :first)
      editor.click
      editor.send_keys(new_content)

      # 保存ボタンをクリック（RichEditor が update で有効化するまで待つ）
      find("#memoEditModal button[title='保存']:not([disabled])", wait: 10).click

      # 書籍詳細に戻ること
      expect(page).to(have_current_path(book_path(book), wait: 10), -> { "current: #{page.current_path}" })
      expect(page).not_to have_selector("#memoEditModal.show", wait: 5)

      # DB に 1 件増え、その content に入力した文字列が含まれること
      book.reload
      expect(book.memos.count).to eq(1)
      created_memo = book.memos.last
      expect(created_memo.content).to include(new_content_suffix)
    end

    it "貼り付けたMarkdownをリッチテキストとして保存する" do
      visit book_path(book)

      expect(page).to have_button("もっと書く", wait: 10)
      click_on "もっと書く"
      expect(page).to have_selector("#memoEditModal.show", wait: 10)

      editor = find("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']", wait: 10, match: :first)
      editor.click

      markdown = <<~MARKDOWN
        # AIの要約

        - 重要な観点
        - 次に読む章

        **強調メモ**

        [公式サイト](https://example.com/path)
      MARKDOWN

      page.execute_script(<<~JS, markdown)
        const editor = document.querySelector("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']");
        const data = new DataTransfer();
        data.setData("text/plain", arguments[0]);
        editor.dispatchEvent(new ClipboardEvent("paste", {
          clipboardData: data,
          bubbles: true,
          cancelable: true
        }));
      JS

      find("#memoEditModal button[title='保存']:not([disabled])", wait: 10).click

      expect(page).to(have_current_path(book_path(book), wait: 10), -> { "current: #{page.current_path}" })
      expect(page).not_to have_selector("#memoEditModal.show", wait: 5)
      created_memo = book.reload.memos.last
      expect(created_memo.content).to include("<h1>AIの要約</h1>")
      expect(created_memo.content).to include("<ul>")
      expect(created_memo.content).to include("<strong>強調メモ</strong>")
      expect(created_memo.content).to include('href="https://example.com/path"')
    end

    it "Markdownリンクを入力すると表示名付きリンクとして保存する" do
      visit book_path(book)

      expect(page).to have_button("もっと書く", wait: 10)
      click_on "もっと書く"
      expect(page).to have_selector("#memoEditModal.show", wait: 10)

      editor = find("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']", wait: 10, match: :first)
      editor.click
      editor.send_keys("[公式サイト](https://example.com/path)")

      find("#memoEditModal button[title='保存']:not([disabled])", wait: 10).click

      expect(page).to(have_current_path(book_path(book), wait: 10), -> { "current: #{page.current_path}" })
      # The URL is unchanged during Turbo submission; wait for the newly persisted card.
      expect(page).to have_selector(".memo-body a", text: "公式サイト", exact_text: true, wait: 10)
      expect(page).not_to have_selector("#memoEditModal.show", wait: 10)

      created_memo = book.reload.memos.last
      expect(created_memo).to be_present
      expect(created_memo.content).to include(">公式サイト</a>")
      expect(created_memo.content).to include('href="https://example.com/path"')
      expect(created_memo.content).not_to include("[公式サイト]")
    end

    it "リンク編集UIで表示名とURLを変更できる" do
      visit book_path(book)

      expect(page).to have_button("もっと書く", wait: 10)
      click_on "もっと書く"
      expect(page).to have_selector("#memoEditModal.show", wait: 10)

      editor = find("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']", wait: 10, match: :first)
      editor.click
      editor.send_keys("旧リンク")
      editor.send_keys([ :control, "a" ])

      find("button[title='リンクを編集']", wait: 10).click
      find("input[aria-label='リンクの表示名']", wait: 10).set("新リンク")
      find("input[aria-label='リンクURL']", wait: 10).set("https://example.com/new")
      click_on "適用"

      find("#memoEditModal button[title='保存']:not([disabled])", wait: 10).click

      expect(page).to(have_current_path(book_path(book), wait: 10), -> { "current: #{page.current_path}" })
      # The URL is unchanged during Turbo submission; wait for the newly persisted card.
      expect(page).to have_selector(".memo-body a", text: "新リンク", exact_text: true, wait: 10)
      expect(page).not_to have_selector("#memoEditModal.show", wait: 10)

      created_memo = book.reload.memos.last
      expect(created_memo).to be_present
      expect(created_memo.content).to include(">新リンク</a>")
      expect(created_memo.content).to include('href="https://example.com/new"')
      expect(created_memo.content).not_to include("旧リンク")
    end

    it "スペースだけの段落を意図した空白として保存する" do
      visit book_path(book)

      expect(page).to have_button("もっと書く", wait: 10)
      click_on "もっと書く"
      expect(page).to have_selector("#memoEditModal.show", wait: 10)

      editor = find("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']", wait: 10, match: :first)
      editor.click
      editor.send_keys("前")
      editor.send_keys(:enter)
      3.times { editor.send_keys(:space) }
      editor.send_keys(:enter)
      editor.send_keys("後")

      find("#memoEditModal button[title='保存']:not([disabled])", wait: 10).click

      expect(page).to(have_current_path(book_path(book), wait: 10), -> { "current: #{page.current_path}" })
      expect(page).not_to have_selector("#memoEditModal.show", wait: 5)

      created_memo = book.reload.memos.last
      expect(created_memo.content).to include("<p>前</p>")
      expect(created_memo.content).to match(/<p>(?:&nbsp;|\u00a0){3}<\/p>/)
      expect(created_memo.content).to include("<p>後</p>")
      expect(created_memo.content).not_to include("ProseMirror-trailingBreak")

      find("[id='memo_#{created_memo.id}'] .memo-body", wait: 10).click
      find("#memoEditModal #rich-editor-root .ProseMirror[contenteditable='true']", wait: 10, match: :first)
      page.execute_script("document.getElementById('memo-edit-form').requestSubmit();")

      expect(page).to(have_current_path(book_path(book), wait: 10), -> { "current: #{page.current_path}" })
      expect(page).not_to have_selector("#memoEditModal.show", wait: 10)

      expect(created_memo.reload.content).to match(/<p>(?:&nbsp;|\u00a0){3}<\/p>/)
      expect(created_memo.content).to include("<p>後</p>")
      expect(created_memo.content).not_to include("ProseMirror-trailingBreak")
    end
  end
end

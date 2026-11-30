require 'rails_helper'

RSpec.describe Book, type: :model do
  describe "ファクトリ" do
    it "有効なファクトリを持つ" do
      expect(build(:book)).to be_valid
    end
  end

  describe "バリデーション" do
    it "タイトルのみ入力されていれば保存できる（他は空）" do
      book = build(:book, title: "タイトルだけの本", author: nil, publisher: nil, page: nil, price: nil, isbn: nil)
      expect(book).to be_valid
    end

    it "タイトルが空だと無効" do
      book = build(:book, title: nil)
      expect(book).not_to be_valid
      expect(book.errors[:title]).to include(": タイトルは必須です")
    end

    it "タイトルが100文字を超えると無効" do
      book = build(:book, title: "あ" * 101)
      expect(book).not_to be_valid
      expect(book.errors[:title]).to include(": タイトルは100文字以内で入力してください")
    end

    it "著者が100文字を超えると無効" do
      book = build(:book, author: "著" * 101)
      expect(book).not_to be_valid
      expect(book.errors[:author]).to include(": 著者は100文字以内で入力してください")
    end

    it "出版社が50文字を超えると無効" do
      book = build(:book, publisher: "社" * 51)
      expect(book).not_to be_valid
      expect(book.errors[:publisher]).to include(": 出版社は50文字以内で入力してください")
    end

    it "ページ数が負だと無効" do
      book = build(:book, page: -1)
      expect(book).not_to be_valid
      expect(book.errors[:page]).to include(": ページ数は50560ページ以下で入力してください")
    end

    it "ページ数が50561だと無効" do
      book = build(:book, page: 50_561)
      expect(book).not_to be_valid
      expect(book.errors[:page]).to include(": ページ数は50560ページ以下で入力してください")
    end

    it "金額がマイナスだと無効" do
      book = build(:book, price: -1)
      expect(book).not_to be_valid
      expect(book.errors[:price]).to include(": 金額は100万円以下で指定してください")
    end

    it "金額が100万円超だと無効" do
      book = build(:book, price: 1_000_001)
      expect(book).not_to be_valid
      expect(book.errors[:price]).to include(": 金額は100万円以下で指定してください")
    end

    it "ISBNが14文字だと無効" do
      book = build(:book, isbn: "12345678901234")
      expect(book).not_to be_valid
      expect(book.errors[:isbn]).to include(": ISBNは数字とXのみで13文字以内で入力してください")
    end

    it "ISBNが不正文字を含むと無効" do
      book = build(:book, isbn: "978abc@@@")
      expect(book).not_to be_valid
      expect(book.errors[:isbn]).to include(": ISBNは数字とXのみで13文字以内で入力してください")
    end

    it "ISBNがXを含んで13文字以内なら有効" do
      book = build(:book, isbn: "123456789X")
      expect(book).to be_valid
    end

    it "ISBNが同一ユーザーで重複すると無効" do
      user = create(:user)
      create(:book, user: user, isbn: "9781234567890")
      duplicate = build(:book, user: user, isbn: "9781234567890")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:isbn]).to include(": この書籍は本棚に登録済みです")
    end

    it "別ユーザーなら同じISBNで保存可能" do
      create(:book, user: create(:user), isbn: "9781234567890")
      other = build(:book, user: create(:user), isbn: "9781234567890")
      expect(other).to be_valid
    end

    it "ISBNが空文字列ならnilに正規化される" do
      book = build(:book, isbn: "")
      book.validate
      expect(book.isbn).to be_nil
      expect(book).to be_valid
    end
  end

  describe "アソシエーション" do
    it { is_expected.to belong_to(:user) }
    it { is_expected.to have_many(:memos).dependent(:destroy) }
    it { is_expected.to have_many(:images).dependent(:destroy) }
    it { is_expected.to have_many(:book_tag_assignments).dependent(:destroy) }
    it { is_expected.to have_many(:user_tags).through(:book_tag_assignments) }

    it "book_cover_s3 が ActiveStorage アタッチメントとして使用できる" do
      expect(Book.new).to respond_to(:book_cover_s3)
    end
  end

  describe "タグ機能" do
    it "タグを付与できる" do
      user = create(:user)
      book = create(:book, user: user)
      tag1 = create(:user_tag, user: user, name: "思想")
      tag2 = create(:user_tag, user: user, name: "文学")
      book.book_tag_assignments.create!(user_tag: tag1, user: user)
      book.book_tag_assignments.create!(user_tag: tag2, user: user)
      expect(book.user_tags.map(&:name)).to include("思想", "文学")
    end
  end

  describe "ステータス(enum)" do
    it "初期状態は want_to_read" do
      book = build(:book)
      expect(book.status).to eq("want_to_read")
    end

    it "statusを変更できる" do
      book = build(:book, status: :reading)
      expect(book.status).to eq("reading")
      book.status = :finished
      expect(book.status).to eq("finished")
    end
  end

  describe "pg_search_scope :search_by_title_and_author" do
    let(:user) { create(:user) }
    let!(:book1) { create(:book, title: "星の王子さま", author: "サン＝テグジュペリ", user: user) }
    let!(:book2) { create(:book, title: "アルケミスト", author: "パウロ・コエーリョ", user: user) }

    it "タイトルで検索できる" do
      results = Book.search_by_title_and_author("星の王子")
      expect(results).to include(book1)
      expect(results).not_to include(book2)
    end

    it "著者名で検索できる" do
      results = Book.search_by_title_and_author("パウロ")
      expect(results).to include(book2)
      expect(results).not_to include(book1)
    end
  end

  describe "現在ページと総ページ数の整合性" do
    it "総ページ数が既知なら現在ページが超過しない" do
      expect(build(:book, page: 100, current_page: 100)).to be_valid
      expect(build(:book, page: 100, current_page: 101)).not_to be_valid
    end

    it "総ページ数が未設定または0の場合は現在ページを記録できる" do
      expect(build(:book, page: nil, current_page: 100)).to be_valid
      expect(build(:book, page: 0, current_page: 100)).to be_valid
    end

    it "既存の不整合データを無関係な編集で変更せず、進捗の変更時は検証する" do
      book = create(:book, page: 100, current_page: 90)
      book.update_columns(current_page: 110)
      expect(book.update(title: "updated title")).to eq(true)
      expect(book.update(page: 105)).to eq(false)
      expect(book.reload.current_page).to eq(110)
      expect(book.update(current_page: 100)).to eq(true)
    end
  end

  describe "current_page のバリデーション" do
    it "nil を許可する" do
      expect(build(:book, current_page: nil)).to be_valid
    end

    it "0以上の整数を許可する" do
      expect(build(:book, current_page: 0)).to be_valid
      expect(build(:book, current_page: 120)).to be_valid
    end

    it "負の値は無効" do
      book = build(:book, current_page: -1)
      expect(book).not_to be_valid
      expect(book.errors[:current_page]).to be_present
    end
  end

  describe "読書スケジュールの算出メソッド" do
    describe "#reading_progress_ratio" do
      it "総ページと現在ページから進捗率を返す" do
        expect(build(:book, page: 200, current_page: 50).reading_progress_ratio).to eq(0.25)
      end

      it "総ページや現在ページが不明なら nil" do
        expect(build(:book, page: nil, current_page: 50).reading_progress_ratio).to be_nil
        expect(build(:book, page: 200, current_page: nil).reading_progress_ratio).to be_nil
        expect(build(:book, page: 0, current_page: 10).reading_progress_ratio).to be_nil
      end

      it "現在ページが総ページを超えても 1.0 を上限にする" do
        expect(build(:book, page: 100, current_page: 150).reading_progress_ratio).to eq(1.0)
      end
    end

    describe "#pages_remaining" do
      it "残りページ数を返す" do
        expect(build(:book, page: 200, current_page: 50).pages_remaining).to eq(150)
      end

      it "読了ページを超えても 0 未満にはならない" do
        expect(build(:book, page: 100, current_page: 150).pages_remaining).to eq(0)
      end

      it "算出不能なら nil" do
        expect(build(:book, page: nil, current_page: 50).pages_remaining).to be_nil
      end
    end

    describe "#days_remaining" do
      it "目標日までの残り日数を返す" do
        book = build(:book, target_finish_on: Date.new(2026, 7, 10))
        expect(book.days_remaining(from: Date.new(2026, 7, 5))).to eq(5)
      end

      it "過ぎていれば負を返す" do
        book = build(:book, target_finish_on: Date.new(2026, 7, 1))
        expect(book.days_remaining(from: Date.new(2026, 7, 5))).to eq(-4)
      end

      it "目標日未設定なら nil" do
        expect(build(:book, target_finish_on: nil).days_remaining).to be_nil
      end
    end

    describe "#required_daily_pages" do
      it "残りページを残り日数で割って切り上げる" do
        book = build(:book, page: 200, current_page: 50, target_finish_on: Date.new(2026, 7, 12))
        expect(book.required_daily_pages(from: Date.new(2026, 7, 5))).to eq(22) # 150 / 7 = 21.4 -> 22
      end

      it "当日・超過なら残り全ページを返す" do
        book = build(:book, page: 200, current_page: 50, target_finish_on: Date.new(2026, 7, 5))
        expect(book.required_daily_pages(from: Date.new(2026, 7, 5))).to eq(150)
      end

      it "算出不能なら nil" do
        expect(build(:book, page: 200, current_page: 50, target_finish_on: nil).required_daily_pages).to be_nil
        expect(build(:book, page: nil, current_page: nil, target_finish_on: Date.current).required_daily_pages).to be_nil
      end
    end

    describe "#reading_schedule_status" do
      it "目標日未設定なら :no_target" do
        expect(build(:book, status: :reading, target_finish_on: nil).reading_schedule_status).to eq(:no_target)
      end

      it "目標日が過去なら :overdue" do
        book = build(:book, status: :reading, target_finish_on: Date.new(2026, 7, 1))
        expect(book.reading_schedule_status(from: Date.new(2026, 7, 5))).to eq(:overdue)
      end

      it "目標日が当日なら :due_today" do
        book = build(:book, status: :reading, target_finish_on: Date.new(2026, 7, 5))
        expect(book.reading_schedule_status(from: Date.new(2026, 7, 5))).to eq(:due_today)
      end

      it "目標日が未来なら :on_track" do
        book = build(:book, status: :reading, target_finish_on: Date.new(2026, 7, 10))
        expect(book.reading_schedule_status(from: Date.new(2026, 7, 5))).to eq(:on_track)
      end

      it "読了済みなら :finished" do
        expect(build(:book, status: :finished, target_finish_on: Date.new(2026, 7, 1)).reading_schedule_status).to eq(:finished)
      end
    end
  end

  describe "started_on の自動記録" do
    it "ステータスが読書中に変わったとき今日が記録される" do
      book = create(:book, status: :want_to_read)
      expect {
        book.update!(status: :reading)
      }.to change { book.reload.started_on }.from(nil).to(Date.current)
    end

    it "すでに設定済みなら上書きしない" do
      book = create(:book, status: :want_to_read, started_on: Date.new(2026, 7, 1))
      book.update!(status: :reading)
      expect(book.reload.started_on).to eq(Date.new(2026, 7, 1))
    end

    it "読書中として作成された本にも記録される" do
      expect(create(:book, status: :reading).started_on).to eq(Date.current)
    end

    it "読書中以外への変更では記録されない" do
      book = create(:book, status: :want_to_read)
      book.update!(status: :finished)
      expect(book.reload.started_on).to be_nil
    end
  end

  describe "#cover_image?" do
    it "外部URLの書影があれば true" do
      expect(build(:book, book_cover: "https://example.com/cover.jpg").cover_image?).to be true
    end

    it "書影がなければ false" do
      expect(build(:book, book_cover: nil).cover_image?).to be false
    end
  end
end

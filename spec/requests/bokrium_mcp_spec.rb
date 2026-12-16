require "rails_helper"

RSpec.describe "Bokrium MCP", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user) }
  let(:other) { create(:user) }
  let(:redirect_uri) { "https://chatgpt.com/connector_platform_oauth_redirect" }
  let(:application) { Doorkeeper::Application.create!(name: "Test ChatGPT", redirect_uri: redirect_uri, confidential: false, scopes: BokriumMcp::Settings::SCOPES.join(" ")) }
  let(:verifier) { "a" * 43 }
  let(:resource) { "https://bokrium.test/mcp" }
  let(:auth_params) do
    { client_id: application.uid, redirect_uri: redirect_uri, response_type: "code", state: "test-state",
      scope: BokriumMcp::Settings::SCOPES.join(" "), resource: resource,
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false), code_challenge_method: "S256" }
  end

  around do |example|
    previous = ENV["MCP_PUBLIC_URL"]
    ENV["MCP_PUBLIC_URL"] = "https://bokrium.test"
    example.run
  ensure
    ENV["MCP_PUBLIC_URL"] = previous
  end

  before { host! "bokrium.test"; https! }

  def login(person = user)
    post user_session_path, params: { user: { email: person.email, password: person.password } }
    expect(response).to have_http_status(:redirect)
  end

  def authorize(scope: auth_params[:scope])
    get "/mcp/oauth/authorize", params: auth_params.merge(scope: scope)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Bokrium への接続を許可")
    form = Nokogiri::HTML(response.body).at_css("form")
    fields = form.css("input[type=hidden]").to_h { |input| [ input["name"], input["value"] ] }
    post "/mcp/oauth/authorize", params: fields
    expect(response).to have_http_status(:redirect)
    callback = URI.parse(response.location)
    expect(callback.host).to eq("chatgpt.com")
    query = URI.decode_www_form(callback.query).to_h
    expect(query).to include("iss" => "https://bokrium.test", "state" => "test-state")
    query.fetch("code")
  end

  def exchange(code, **overrides)
    post "/mcp/oauth/token", params: { grant_type: "authorization_code", code: code, client_id: application.uid,
      redirect_uri: redirect_uri, code_verifier: verifier, resource: resource }.merge(overrides)
  end

  def link(scope: auth_params[:scope])
    login
    code = authorize(scope: scope)
    exchange(code)
    expect(response).to have_http_status(:ok)
    @bearer = response.parsed_body.fetch("access_token")
    @bearer
  end

  def rpc(method, params = {}, bearer: @bearer, id: 1, extra_headers: {})
    headers = { "Accept" => "application/json, text/event-stream", "MCP-Protocol-Version" => "2025-11-25" }
    headers["Authorization"] = "Bearer #{bearer}" if bearer
    post "/mcp", params: { jsonrpc: "2.0", id: id, method: method, params: params }, as: :json, headers: headers.merge(extra_headers)
    response.parsed_body if response.media_type == "application/json" && response.body.present?
  end

  def call_tool(name, arguments = {}, **options)
    result = rpc("tools/call", { name: name, arguments: arguments }, **options)
    expect(response).to have_http_status(:ok)
    result.fetch("result")
  end

  def ok_tool(name, arguments = {}, **options)
    result = call_tool(name, arguments, **options)
    expect(result["isError"]).to eq(false), result.inspect
    result.fetch("structuredContent")
  end

  def approve(kind, id)
    preview = ok_tool("prepare_deletion", { kind: kind, id: id })
    uri = URI.parse(preview.fetch("confirmation_url"))
    get uri.request_uri
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("削除確認")
    token = Nokogiri::HTML(response.body).at_css("input[name=preview_token]")["value"]
    post "/mcp/confirm-deletion", params: { preview_token: token }
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body).at_css("textarea").text.strip
  end

  it "discovers canonical OAuth endpoints and requires bearer access, even if signed in" do
    get "/.well-known/oauth-protected-resource/mcp"
    expect(response.parsed_body).to include("resource" => resource, "authorization_servers" => [ "https://bokrium.test" ])
    get "/.well-known/oauth-authorization-server"
    expect(response.parsed_body).to include("code_challenge_methods_supported" => [ "S256" ], "authorization_response_iss_parameter_supported" => true)
    login
    rpc("tools/list", bearer: nil)
    expect(response).to have_http_status(:unauthorized)
    expect(response.headers["WWW-Authenticate"]).to include("oauth-protected-resource/mcp")
    rpc("tools/list", bearer: "invalid-token")
    expect(response).to have_http_status(:unauthorized)
  end

  it "uses actual login, consent and PKCE exchange, rejects invalid resource, verifier and reuse" do
    get "/mcp/oauth/authorize", params: auth_params
    expect(response).to have_http_status(:redirect)
    expect(response.location).to include("/users/sign_in")
    login
    get "/mcp/oauth/authorize", params: auth_params.merge(resource: "https://other.test/mcp")
    expect(response).to have_http_status(:bad_request)
    get "/mcp/oauth/authorize", params: auth_params.merge(code_challenge_method: "plain")
    expect(response).to have_http_status(:bad_request)
    code = authorize
    exchange(code, resource: "https://wrong.test/mcp")
    expect(response).to have_http_status(:bad_request)
    exchange(code, code_verifier: "b" * 43)
    expect(response).to have_http_status(:bad_request)
    exchange(code)
    expect(response).to have_http_status(:ok)
    @bearer = response.parsed_body.fetch("access_token")
    stored = Doorkeeper::AccessToken.by_token(@bearer)
    expect(stored.token).not_to eq(@bearer)
    expect(stored.resource).to eq(resource)
    exchange(code)
    expect(response).to have_http_status(:bad_request)
    initialized = rpc("initialize", { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "test", version: "1" } })
    expect(initialized.dig("result", "serverInfo", "name")).to eq("bokrium")
    tools = rpc("tools/list").dig("result", "tools")
    expect(tools.map { |tool| tool["name"] }).to include("create_book", "set_reading_record", "delete_record")
    deletion = tools.find { |tool| tool["name"] == "delete_record" }
    expect(deletion.dig("annotations", "destructiveHint")).to eq(true)
    expect(deletion.dig("_meta", "securitySchemes", 0, "scopes")).to eq([ "bokrium:delete" ])
  end

  it "creates, reads and updates book and reading data and private memos" do
    link
    book = ok_tool("create_book", { title: "MCP テスト本", page: 300 })
    expect(user.books.find(book.fetch("id")).title).to eq("MCP テスト本")
    id = book.fetch("id")
    expect(ok_tool("list_books", { query: "MCP" }).fetch("items").map { |b| b["id"] }).to eq([ id ])
    expect(ok_tool("update_book", { book_id: id, author: "著者" })["author"]).to eq("著者")
    expect(ok_tool("get_book", { book_id: id })["page"]).to eq(300)
    reading = ok_tool("set_reading_record", { book_id: id, status: "reading", current_page: 150, target_finish_on: "2026-12-31" })
    expect(reading).to include("status" => "reading", "progress_ratio" => 0.5, "target_finish_on" => "2026-12-31")
    expect(ok_tool("get_reading_record", { book_id: id })["current_page"]).to eq(150)
    memo = ok_tool("create_memo", { book_id: id, content: "初回メモ" })
    expect(memo["visibility"]).to eq("only_me")
    expect(ok_tool("update_memo", { memo_id: memo.fetch("id"), content: "更新メモ" })["content"]).to eq("更新メモ")
    expect(ok_tool("list_memos", { book_id: id }).fetch("items").first["excerpt"]).to eq("更新メモ")
    expect(ok_tool("get_memo", { memo_id: memo.fetch("id") })["content"]).to eq("更新メモ")
    expect(call_tool("update_book", { book_id: id, user_id: other.id })["isError"]).to eq(true)
    expect(call_tool("set_reading_record", { book_id: id, started_on: "2026-02-30" })["isError"]).to eq(true)
  end

  it "validates progress against known totals and reads, writes and clears the completion date" do
    link(scope: "bokrium:read bokrium:write")
    book = create(:book, user: user, page: 100)
    expect(call_tool("set_reading_record", { book_id: book.id, current_page: 101 })["isError"]).to eq(true)
    expect(book.reload.current_page).to be_nil
    record = ok_tool("set_reading_record", { book_id: book.id, status: "finished", current_page: 100, finished_on: "2026-11-29" })
    expect(record).to include("finished_on" => "2026-11-29", "progress_ratio" => 1.0)
    expect(ok_tool("get_book", { book_id: book.id })).to include("finished_on" => "2026-11-29", "progress_ratio" => 1.0)
    expect(ok_tool("list_books").fetch("items").sole).to include("finished_on" => "2026-11-29", "progress_ratio" => 1.0)
    expect(ok_tool("get_reading_record", { book_id: book.id })["finished_on"]).to eq("2026-11-29")
    expect(call_tool("update_book", { book_id: book.id, page: 99 })["isError"]).to eq(true)
    expect(book.reload.page).to eq(100)
    expect(call_tool("set_reading_record", { book_id: book.id, finished_on: "2026-02-30" })["isError"]).to eq(true)
    expect(ok_tool("set_reading_record", { book_id: book.id, finished_on: nil })["finished_on"]).to be_nil
    ok_tool("update_book", { book_id: book.id, page: nil })
    expect(ok_tool("set_reading_record", { book_id: book.id, current_page: 120 })["progress_ratio"]).to be_nil
  end

  it "searches a normalized ISBN without writing, then registers the selected catalog candidate" do
    link(scope: "bokrium:read bokrium:write")
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    isbn = "9780306406157"
    catalog = { summary: { title: "Catalog test", author: "Author", publisher: "Publisher", isbn: isbn, page: "250", cover: "https://example.test/book.jpg" } }
    lookup = stub_request(:get, "https://api.openbd.jp/v1/get?isbn=#{isbn}").to_return(status: 200, body: [ catalog ].to_json)
    expect(call_tool("search_books_by_isbn", { isbn: "12345" })["isError"]).to eq(true)
    expect(user.books.count).to eq(0)
    result = ok_tool("search_books_by_isbn", { isbn: "0-306-40615-2" })
    expect(result["isbn"]).to eq(isbn)
    candidate = result.fetch("candidates").sole
    expect(candidate).to include("title" => "Catalog test", "isbn" => isbn, "page" => 250)
    expect(user.books.count).to eq(0)
    expect(ok_tool("search_books_by_isbn", { isbn: isbn }).fetch("candidates").size).to eq(1)
    expect(lookup).to have_been_requested.once
    registered = ok_tool("register_book_from_isbn", { candidate_token: candidate.fetch("candidate_token"), status: "reading" })
    expect(registered).to include("isbn" => isbn, "page" => 250, "status" => "reading")
    expect(user.books.find(registered.fetch("id")).book_cover).to eq("https://example.test/book.jpg")
    expect(call_tool("register_book_from_isbn", { candidate_token: candidate.fetch("candidate_token") })["isError"]).to eq(true)
    expect(user.books.count).to eq(1)
  end

  it "bounds catalog searches and requires write scope to register a candidate" do
    link(scope: "bokrium:read")
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    isbn = "9780306406157"
    allow(BookApis::IsbnLookup).to receive(:fetch).with(isbn).and_return({ title: "Catalog test", isbn: isbn })
    result = ok_tool("search_books_by_isbn", { isbn: isbn })
    token = result.fetch("candidates").sole.fetch("candidate_token")
    expect(call_tool("register_book_from_isbn", { candidate_token: token })["isError"]).to eq(true)
    9.times { ok_tool("search_books_by_isbn", { isbn: isbn }) }
    expect(call_tool("search_books_by_isbn", { isbn: isbn })["isError"]).to eq(true)
    expect(BookApis::IsbnLookup).to have_received(:fetch).exactly(10).times
    expect(user.books.count).to eq(0)
  end

  it "returns an empty catalog result and expires previously selected candidates" do
    link(scope: "bokrium:read bokrium:write")
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    isbn = "9780306406157"
    allow(BookApis::IsbnLookup).to receive(:fetch).with(isbn).and_return(nil, { title: "Catalog test", isbn: isbn })
    expect(ok_tool("search_books_by_isbn", { isbn: isbn }).fetch("candidates")).to be_empty
    candidate = ok_tool("search_books_by_isbn", { isbn: isbn }).fetch("candidates").sole
    travel 11.minutes do
      expect(call_tool("register_book_from_isbn", { candidate_token: candidate.fetch("candidate_token") })["isError"]).to eq(true)
    end
    expect(user.books.count).to eq(0)
  end

  it "keeps ISBN selections scoped to the connection that searched" do
    link(scope: "bokrium:read bokrium:write")
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    isbn = "9780306406157"
    allow(BookApis::IsbnLookup).to receive(:fetch).with(isbn).and_return({ title: "Catalog test", isbn: isbn })
    candidate = ok_tool("search_books_by_isbn", { isbn: isbn }).fetch("candidates").sole
    original_bearer = @bearer
    delete destroy_user_session_path
    login(other)
    code = authorize(scope: "bokrium:read bokrium:write")
    exchange(code)
    other_bearer = response.parsed_body.fetch("access_token")
    expect(call_tool("register_book_from_isbn", { candidate_token: candidate.fetch("candidate_token") }, bearer: other_bearer)["isError"]).to eq(true)
    expect(other.books.count).to eq(0)
    expect(ok_tool("register_book_from_isbn", { candidate_token: candidate.fetch("candidate_token") }, bearer: original_bearer)["isbn"]).to eq(isbn)
  end

  it "creates, edits, lists, assigns and unassigns owned tags without deleting the tag or book" do
    link(scope: "bokrium:read bokrium:write")
    book = create(:book, user: user)
    foreign_book = create(:book, user: other)
    foreign_tag = create(:user_tag, user: other, name: "Other tag")
    tag = ok_tool("create_tag", { name: "Science", color: "#123456" })
    id = tag.fetch("id")
    expect(call_tool("create_tag", { name: "Science", color: "#ffffff" })["isError"]).to eq(true)
    expect(ok_tool("update_tag", { tag_id: id, name: "Research" })).to include("name" => "Research", "color" => "#123456")
    expect(ok_tool("list_tags").fetch("items").map { |t| t["id"] }).to eq([ id ])
    2.times { expect(ok_tool("set_book_tag", { book_id: book.id, tag_id: id, assigned: true })["assigned"]).to eq(true) }
    expect(book.book_tag_assignments.count).to eq(1)
    expect(ok_tool("list_tags", { book_id: book.id }).fetch("items").sole["id"]).to eq(id)
    expect(ok_tool("list_books", { tag_id: id }).fetch("items").sole["id"]).to eq(book.id)
    expect(call_tool("set_book_tag", { book_id: foreign_book.id, tag_id: id, assigned: true })["isError"]).to eq(true)
    expect(call_tool("set_book_tag", { book_id: book.id, tag_id: foreign_tag.id, assigned: true })["isError"]).to eq(true)
    expect(call_tool("update_tag", { tag_id: foreign_tag.id, name: "No" })["isError"]).to eq(true)
    expect(call_tool("list_tags", { book_id: foreign_book.id })["isError"]).to eq(true)
    expect(call_tool("list_books", { tag_id: foreign_tag.id })["isError"]).to eq(true)
    expect(call_tool("prepare_deletion", { kind: "tag", id: id })["isError"]).to eq(true)
    2.times { expect(ok_tool("set_book_tag", { book_id: book.id, tag_id: id, assigned: false })["assigned"]).to eq(false) }
    expect(book.book_tag_assignments.count).to eq(0)
    expect(UserTag.exists?(id)).to eq(true)
    expect(Book.exists?(book.id)).to eq(true)
  end

  it "uses the existing browser-confirmed deletion path for a tag and preserves the book" do
    link
    book = create(:book, user: user)
    tag = create(:user_tag, user: user)
    ok_tool("set_book_tag", { book_id: book.id, tag_id: tag.id, assigned: true })
    code = approve("tag", tag.id)
    another = create(:book, user: user)
    ok_tool("set_book_tag", { book_id: another.id, tag_id: tag.id, assigned: true })
    expect(call_tool("delete_record", { kind: "tag", id: tag.id, confirmation_code: code })["isError"]).to eq(true)
    code = approve("tag", tag.id)
    expect(UserTag.exists?(tag.id)).to eq(true)
    ok_tool("delete_record", { kind: "tag", id: tag.id, confirmation_code: code })
    expect(UserTag.exists?(tag.id)).to eq(false)
    expect(book.book_tag_assignments.count).to eq(0)
    expect(Book.exists?(book.id)).to eq(true)
  end

  it "searches a title or author in the configured catalog and registers only an explicitly selected result" do
    link(scope: "bokrium:read bokrium:write")
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    isbn = "9780306406157"
    item = { title: "Catalog example", author: "Author", publisher: "Publisher", isbn: isbn, page: 200 }
    allow(BookApis::RakutenService).to receive(:search_by_title_or_author).with(type: "title", query: "Catalog", page: 1, hits: 30).and_return({ items: [ item ], total_count: 31 })
    allow(BookApis::GoogleBooksService).to receive(:fetch_by_title_or_author).with("inauthor:Author", 2).and_return({ items: [ { title: "No ISBN" } ], total_count: 31 })
    catalog = ok_tool("search_books_by_title_or_author", { query: "Catalog" })
    expect(catalog).to include("total_count" => 31, "next_page" => 2)
    expect(user.books.count).to eq(0)
    candidate = catalog.fetch("candidates").sole
    expect(ok_tool("register_book_from_search", { candidate_token: candidate.fetch("candidate_token") })).to include("isbn" => isbn, "page" => 200)
    expect(user.books.count).to eq(1)
    google = ok_tool("search_books_by_title_or_author", { query: "Author", type: "author", engine: "google", page: 2 })
    expect(google.fetch("candidates").sole).to include("title" => "No ISBN", "isbn" => nil)
  end

  it "filters and sorts the owner's bookshelf, returns the cover and reading plan" do
    link(scope: "bokrium:read bokrium:write")
    first = create(:book, user: user, title: "Alpha", page: 200, current_page: 100, status: :reading, target_finish_on: Date.current + 10, book_cover: "https://example.test/cover.jpg")
    second = create(:book, user: user, title: "Beta")
    create(:book, user: other, title: "Aardvark")
    one = create(:user_tag, user: user, name: "One")
    two = create(:user_tag, user: user, name: "Two")
    ok_tool("set_book_tag", { book_id: first.id, tag_id: one.id, assigned: true })
    ok_tool("set_book_tag", { book_id: second.id, tag_id: two.id, assigned: true })
    create(:memo, user: user, book: first, content: "Private topic", visibility: Memo::VISIBILITY[:only_me])
    result = ok_tool("list_books", { tag_ids: [ one.id, two.id ], sort: "title_asc", limit: 1 })
    expect(result.fetch("items").sole["id"]).to eq(first.id)
    expect(result["next_page"]).to eq(2)
    expect(ok_tool("list_books", { tag_ids: [ one.id, two.id ], memo_visibility: "only_me" }).fetch("items").sole["id"]).to eq(first.id)
    expect(ok_tool("list_books", { sort: "latest_memo" }).fetch("items").first["id"]).to eq(first.id)
    expect(ok_tool("get_book_cover", { book_id: first.id })).to include("has_cover" => true, "cover_url" => "https://example.test/cover.jpg")
    plan = ok_tool("list_reading_plan").fetch("items").sole
    expect(plan).to include("pages_remaining" => 100, "days_remaining" => 10, "required_daily_pages" => 10, "schedule_status" => "on_track")
  end

  it "finds and samples the owner's memos and exports bounded CSV pages" do
    link(scope: "bokrium:read")
    book = create(:book, user: user, title: "=Literal title")
    another = create(:book, user: user, title: "Second")
    memo = create(:memo, user: user, book: book, content: "research topic")
    create(:memo, user: other, book: create(:book, user: other), content: "research topic")
    result = ok_tool("search_memos", { query: "research" })
    expect(result.fetch("items").map { |m| m["id"] }).to eq([ memo.id ])
    expect(ok_tool("random_memos", { count: 3 }).fetch("items").map { |m| m["id"] }).to eq([ memo.id ])
    csv = ok_tool("export_books_csv", { limit: 1 })
    expect(CSV.parse(csv.fetch("csv"), headers: true).first["title"]).to eq("'=Literal title")
    expect(csv.fetch("next_after_id")).to eq(book.id)
    expect(CSV.parse(ok_tool("export_books_csv", { after_id: book.id }).fetch("csv"), headers: true).first["title"]).to eq(another.title)
  end

  it "requires actual browser approval to share a memo and returns only the confirmed link" do
    link(scope: "bokrium:read bokrium:write")
    memo = create(:memo, user: user, book: create(:book, user: user), content: "Share example", visibility: Memo::VISIBILITY[:only_me])
    preview = ok_tool("prepare_memo_sharing", { memo_id: memo.id, visibility: "link_only" })
    expect(memo.reload.shared?).to eq(false)
    get URI.parse(preview.fetch("confirmation_url")).request_uri
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Share example")
    token = Nokogiri::HTML(response.body).at_css("input[name=preview_token]")["value"]
    post "/mcp/confirm-sharing", params: { preview_token: token }
    expect(response).to have_http_status(:ok)
    code = Nokogiri::HTML(response.body).at_css("textarea").text.strip
    expect(memo.reload.shared?).to eq(false)
    shared = ok_tool("set_memo_visibility", { memo_id: memo.id, visibility: "link_only", confirmation_code: code })
    expect(shared.fetch("share_url")).to start_with("https://bokrium.test/")
    expect(memo.reload.shared?).to eq(true)
    get URI.parse(shared.fetch("share_url")).request_uri
    expect(response).to have_http_status(:ok)
    expect(ok_tool("get_memo", { memo_id: memo.id })).not_to have_key("share_url")
    private_preview = ok_tool("prepare_memo_sharing", { memo_id: memo.id, visibility: "only_me" })
    get URI.parse(private_preview.fetch("confirmation_url")).request_uri
    token = Nokogiri::HTML(response.body).at_css("input[name=preview_token]")["value"]
    post "/mcp/confirm-sharing", params: { preview_token: token }
    code = Nokogiri::HTML(response.body).at_css("textarea").text.strip
    expect(ok_tool("set_memo_visibility", { memo_id: memo.id, visibility: "only_me", confirmation_code: code })).not_to have_key("share_url")
    expect(memo.reload.shared?).to eq(false)
  end

  it "requires a fresh approval if a memo changes after consent" do
    link(scope: "bokrium:read bokrium:write")
    memo = create(:memo, user: user, book: create(:book, user: user), content: "First version", visibility: Memo::VISIBILITY[:only_me])
    preview = ok_tool("prepare_memo_sharing", { memo_id: memo.id, visibility: "link_only" })
    get URI.parse(preview.fetch("confirmation_url")).request_uri
    token = Nokogiri::HTML(response.body).at_css("input[name=preview_token]")["value"]
    post "/mcp/confirm-sharing", params: { preview_token: token }
    code = Nokogiri::HTML(response.body).at_css("textarea").text.strip
    ok_tool("update_memo", { memo_id: memo.id, content: "Revised version" })
    expect(call_tool("set_memo_visibility", { memo_id: memo.id, visibility: "link_only", confirmation_code: code })["isError"]).to eq(true)
    expect(memo.reload.shared?).to eq(false)
  end

  it "preserves the existing visibility of shared memos without returning public tokens" do
    link
    book = create(:book, user: user)
    memo = create(:memo, book: book, user: user, visibility: Memo::VISIBILITY.fetch(:link_only))
    original_token = memo.public_token
    result = ok_tool("update_memo", { memo_id: memo.id, content: "更新内容" })
    expect(result).to include("visibility" => "link_only", "content" => "更新内容")
    expect(result).not_to have_key("public_token")
    expect(memo.reload.public_token).to eq(original_token)
  end

  it "does not read, create under, update or delete other users' records" do
    book = create(:book, user: other)
    memo = create(:memo, book: book, user: other)
    link
    expect(ok_tool("list_books").fetch("items")).to be_empty
    [ [ "get_book", { book_id: book.id } ], [ "update_book", { book_id: book.id, title: "changed" } ],
      [ "create_memo", { book_id: book.id, content: "no" } ], [ "get_memo", { memo_id: memo.id } ],
      [ "update_memo", { memo_id: memo.id, content: "no" } ], [ "prepare_deletion", { kind: "book", id: book.id } ],
      [ "set_reading_record", { book_id: book.id, status: "finished" } ] ].each do |name, args|
      expect(call_tool(name, args)["isError"]).to eq(true)
    end
    expect(book.reload.title).not_to eq("changed")
    expect(memo.reload.content).to eq("テストメモ")
  end

  it "requires scopes and rejects expired/revoked/wrong-resource tokens" do
    link(scope: "bokrium:read")
    expect(ok_tool("list_books").fetch("items")).to be_empty
    result = call_tool("create_book", { title: "not allowed" })
    expect(result["isError"]).to eq(true)
    expect(result.dig("_meta", "mcp/www_authenticate", 0)).to include("bokrium:write")
    token = Doorkeeper::AccessToken.by_token(@bearer)
    token.update!(resource: "https://wrong.test/mcp")
    rpc("tools/list")
    expect(response).to have_http_status(:unauthorized)
    token.update!(resource: resource, created_at: 1.hour.ago)
    rpc("tools/list")
    expect(response).to have_http_status(:unauthorized)
    token.update!(created_at: Time.current, revoked_at: Time.current)
    rpc("tools/list")
    expect(response).to have_http_status(:unauthorized)
  end

  it "requires a real, logged-in browser approval before deleting and clearing records" do
    link
    book = create(:book, user: user, status: :reading, current_page: 100, finished_on: Date.new(2026, 11, 29))
    memo = create(:memo, user: user, book: book)
    expect(call_tool("delete_record", { kind: "memo", id: memo.id, confirmation_code: "fake" })["isError"]).to eq(true)
    expect(Memo.exists?(memo.id)).to eq(true)
    code = approve("memo", memo.id)
    expect(Memo.exists?(memo.id)).to eq(true)
    expect(ok_tool("delete_record", { kind: "memo", id: memo.id, confirmation_code: code })["deleted"]).to eq(true)
    expect(Memo.exists?(memo.id)).to eq(false)
    expect(call_tool("delete_record", { kind: "memo", id: memo.id, confirmation_code: code })["isError"]).to eq(true)
    clear_code = approve("reading_record", book.id)
    ok_tool("delete_record", { kind: "reading_record", id: book.id, confirmation_code: clear_code })
    expect(book.reload).to have_attributes(status: "want_to_read", current_page: nil, started_on: nil, finished_on: nil)
    create(:memo, user: user, book: book)
    book_code = approve("book", book.id)
    book.update!(title: "changed since approval")
    expect(call_tool("delete_record", { kind: "book", id: book.id, confirmation_code: book_code })["isError"]).to eq(true)
    book_code = approve("book", book.id)
    ok_tool("delete_record", { kind: "book", id: book.id, confirmation_code: book_code })
    expect(Book.exists?(book.id)).to eq(false)
    expect(Memo.where(book_id: book.id)).to be_empty
  end

  it "rejects other origins and supports revoking the connection via the existing browser session" do
    link
    rpc("tools/list", extra_headers: { "Origin" => "https://untrusted.test" })
    expect(response).to have_http_status(:forbidden)
    delete "/mcp/connections"
    expect(response).to have_http_status(:see_other)
    rpc("tools/list")
    expect(response).to have_http_status(:unauthorized)
  end

  it "rotates refresh tokens only for offline consent and enforces resource and inactivity expiry" do
    link
    refresh = response.parsed_body.fetch("refresh_token")
    old_bearer = @bearer
    stored = Doorkeeper::AccessToken.by_refresh_token(refresh)
    expect(stored.refresh_token).not_to eq(refresh)
    stored.update!(mcp_refresh_idle_days: 30)
    fields = { grant_type: "refresh_token", client_id: application.uid, refresh_token: refresh, resource: resource }
    post "/mcp/oauth/token", params: fields.merge(resource: "https://wrong.test/mcp")
    expect(response).to have_http_status(:bad_request)
    post "/mcp/oauth/token", params: fields
    expect(response).to have_http_status(:ok)
    @bearer = response.parsed_body.fetch("access_token")
    next_refresh = response.parsed_body.fetch("refresh_token")
    expect(next_refresh).not_to eq(refresh)
    expect(ok_tool("list_books").fetch("items")).to be_empty
    rpc("tools/list", bearer: old_bearer)
    expect(response).to have_http_status(:unauthorized)
    post "/mcp/oauth/token", params: fields
    expect(response).to have_http_status(:bad_request)
    renewed = Doorkeeper::AccessToken.by_refresh_token(next_refresh)
    expect(renewed.mcp_refresh_idle_days).to eq(90)
    renewed.update!(created_at: 89.days.ago)
    post "/mcp/oauth/token", params: fields.merge(refresh_token: next_refresh)
    expect(response).to have_http_status(:ok)
    latest_refresh = response.parsed_body.fetch("refresh_token")
    @bearer = response.parsed_body.fetch("access_token")
    book = ok_tool("create_book", { title: "接続更新後のテスト本" })
    expect(Book.find(book.fetch("id")).user_id).to eq(user.id)

    Doorkeeper::AccessToken.by_refresh_token(latest_refresh).update!(created_at: 91.days.ago)
    post "/mcp/oauth/token", params: fields.merge(refresh_token: latest_refresh)
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.fetch("error")).to eq("invalid_grant")
  end

  it "does not revive an expired refresh token issued before the longer idle window" do
    link
    refresh = response.parsed_body.fetch("refresh_token")
    Doorkeeper::AccessToken.by_refresh_token(refresh).update!(mcp_refresh_idle_days: 30, created_at: 31.days.ago)
    post "/mcp/oauth/token", params: { grant_type: "refresh_token", client_id: application.uid, refresh_token: refresh, resource: resource }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.fetch("error")).to eq("invalid_grant")
  end

  it "rejects a deletion preview used as a confirmation or approved by another user" do
    link
    book = create(:book, user: user)
    preview = ok_tool("prepare_deletion", { kind: "book", id: book.id })
    uri = URI.parse(preview.fetch("confirmation_url"))
    preview_token = URI.decode_www_form(uri.query).to_h.fetch("preview_token")
    expect(call_tool("delete_record", { kind: "book", id: book.id, confirmation_code: preview_token })["isError"]).to eq(true)
    delete destroy_user_session_path
    login(other)
    get uri.request_uri
    expect(response).to have_http_status(:unprocessable_content)
    post "/mcp/confirm-deletion", params: { preview_token: preview_token }
    expect(response).to have_http_status(:unprocessable_content)
    expect(Book.exists?(book.id)).to eq(true)
  end

  it "supports the current 2026-07-28 MCP lifecycle" do
    link
    meta = { "io.modelcontextprotocol/protocolVersion" => "2026-07-28", "io.modelcontextprotocol/clientCapabilities" => {} }
    headers = { "MCP-Protocol-Version" => "2026-07-28", "Mcp-Method" => "server/discover" }
    result = rpc("server/discover", { _meta: meta }, extra_headers: headers)
    result ||= JSON.parse(response.body.lines.find { |line| line.start_with?("data: ") }.delete_prefix("data: "))
    expect(response).to have_http_status(:ok)
    expect(result.dig("result", "supportedVersions")).to include("2026-07-28")
    result = rpc("tools/call", { _meta: meta, name: "list_books", arguments: {} }, extra_headers: headers.merge("Mcp-Method" => "tools/call", "Mcp-Name" => "list_books"))
    result ||= JSON.parse(response.body.lines.find { |line| line.start_with?("data: ") }.delete_prefix("data: "))
    expect(response).to have_http_status(:ok)
    expect(result.dig("result", "structuredContent", "items")).to eq([])
  end

  it "returns the issuer when consent is declined and rejects unregistered redirects" do
    login
    get "/mcp/oauth/authorize", params: auth_params.merge(redirect_uri: "https://unregistered.test/callback")
    expect(response).not_to have_http_status(:redirect)
    delete "/mcp/oauth/authorize", params: auth_params
    expect(response).to have_http_status(:redirect)
    query = URI.decode_www_form(URI.parse(response.location).query).to_h
    expect(query).to include("error" => "access_denied", "iss" => "https://bokrium.test", "state" => "test-state")
    expect(Doorkeeper::AccessGrant.count).to eq(0)
  end

  it "requires CSRF protection on the browser approval POST and expires confirmation codes" do
    link
    book = create(:book, user: user)
    uri = URI.parse(ok_tool("prepare_deletion", { kind: "book", id: book.id }).fetch("confirmation_url"))
    token = URI.decode_www_form(uri.query).to_h.fetch("preview_token")
    begin
      ActionController::Base.allow_forgery_protection = true
      get uri.request_uri
      expect(response).to have_http_status(:ok)
      csrf = Nokogiri::HTML(response.body).at_css("input[name=authenticity_token]")["value"]
      post "/mcp/confirm-deletion", params: { preview_token: token }
      expect(response).to have_http_status(:unprocessable_content)
      post "/mcp/confirm-deletion", params: { preview_token: token, authenticity_token: csrf }
      expect(response).to have_http_status(:ok)
      code = Nokogiri::HTML(response.body).at_css("textarea").text.strip
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
    travel 6.minutes do
      expect(call_tool("delete_record", { kind: "book", id: book.id, confirmation_code: code })["isError"]).to eq(true)
    end
    expect(Book.exists?(book.id)).to eq(true)
  end

  it "is disabled when no HTTPS origin is configured" do
    ENV.delete("MCP_PUBLIC_URL")
    get "/.well-known/oauth-authorization-server"
    expect(response).to have_http_status(:not_found)
    rpc("tools/list")
    expect(response).to have_http_status(:not_found)
  end
end

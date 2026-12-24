# frozen_string_literal: true

# The same for controller tests and for the middleware of apollo_upload_server,
# with real.rb beside it.
src = File.read(File.join(__dir__, "real.rb")); eval(src[0...src.index("\nout = {}")], binding, File.join(__dir__, "real.rb"))
require "action_controller/test_case"; require "stringio"
def up = ActionDispatch::Http::UploadedFile.new(tempfile: Tempfile.new("a").tap { |t| t.write("abc"); t.rewind }, filename: "a.txt", type: "text/plain")
def rk = Rack::Test::UploadedFile.new(StringIO.new("abc"), "text/plain", original_filename: "a.txt")
def ct(**o)
  run("")
  X0Controller.class_eval("def show = (Desk0.new.weigh(params[:order]); head(:ok))")
  t = Class.new(ActionController::TestCase) { tests X0Controller; def test_x = nil }.new("test_x")
  t.instance_eval { setup_controller_request_and_response; @routes = R }
  Desk0.seen = :never; t.process(:show, **o); Object.instance_method(:class).bind_call(Desk0.seen)
rescue Exception => e
  "ERR #{e.class} #{e.message[0,100]}"
end
puts "POST rack file #{ct(method: "POST", params: { order: rk })}"
puts "POST nested file #{ct(method: "POST", params: { order: [rk] })}"
puts "GET file #{ct(method: "GET", params: { order: rk })}"
puts "GET sym #{ct(method: "GET", params: { order: :a })}"
puts "GET date #{ct(method: "GET", params: { order: Date.current })}"
puts "POST json #{ct(method: "POST", params: { order: Date.current }, as: :json)}"
puts "POST nil #{ct(method: "POST", params: { order: nil })}"
puts "POST int #{ct(method: "POST", params: { order: 3 })}"
puts "POST as html #{ct(method: "POST", params: { order: 3 }, as: :html)}"
puts "POST as url_encoded #{ct(method: "POST", params: { order: Date.current }, as: :url_encoded_form)}"
puts "POST as xml #{ct(method: "POST", params: { order: Date.current }, as: :xml)}"
R.draw { get "x/:order", to: "x0#show" }
require "apollo_upload_server/middleware"
class Ap; def call(e) = (Desk0.seen = ActionDispatch::Request.new(e).params["variables"]["file"]; [200, {}, []]); end
run("")
X0Controller.class_eval("def show = (Desk0.new.weigh(params[:variables][:file]); head(:ok))")
b = "--X\r\nContent-Disposition: form-data; name=\"operations\"\r\n\r\n{\"query\":\"q\",\"variables\":{\"file\":null}}\r\n--X\r\nContent-Disposition: form-data; name=\"map\"\r\n\r\n{\"0\":[\"variables.file\"]}\r\n--X\r\nContent-Disposition: form-data; name=\"0\"; filename=\"a.txt\"\r\nContent-Type: text/plain\r\n\r\nabc\r\n--X--\r\n"
env = Rack::MockRequest.env_for("http://localhost/x", method: "POST", input: b, "HTTP_HOST" => "localhost", "CONTENT_TYPE" => "multipart/form-data; boundary=X", "CONTENT_LENGTH" => b.bytesize.to_s)
r = ApolloUploadServer::Middleware.new(Rails.application).call(env)
puts "apollo #{r[0]} #{Object.instance_method(:class).bind_call(Desk0.seen)}"

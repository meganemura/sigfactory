# frozen_string_literal: true

# The contract of GitHubBub's requests: `GitHubBub.get` and the methods
# beside it give the gem's own response, and what a response says of its
# page is true or false. README.md beside this file says what it stands
# on.
#
# Boundary: the pipeline writes no signature from it. Only the gem does,
# where the booted app holds the reviewed bodies and the request runs at
# least once (the retried_requests gate).

require_relative "../../../contract"

module Contracts
  class GitHubResponses < Contract
    about "GitHubBub's requests give a GitHubBub::Response, a token check gives one, false, or nil, and a response says true or false of its page."

    # The markers are written out: premises are read from the text, with no
    # interpolation.
    stands_on "git_hub_bub",
      "lib/git_hub_bub.rb" => [
        "GitHubBub::<<self#get: Request.get(*args)",
        "GitHubBub::<<self#head: Request.head(*args)",
        "GitHubBub::<<self#post: Request.post(*args)",
        "GitHubBub::<<self#put: Request.put(*args)",
        "GitHubBub::<<self#patch: Request.patch(*args)",
        "GitHubBub::<<self#delete: Request.delete(*args)",
        "GitHubBub::<<self#valid_token?: return response if response.success?",
        "GitHubBub::<<self#valid_token?: false if response.status == 404"
      ],
      "lib/git_hub_bub/request.rb" => [
        "GitHubBub::Request.get: new(url, query, options).get",
        "GitHubBub::Request.head: new(url, query, options).head",
        "GitHubBub::Request.post: new(url, query, options).post",
        "GitHubBub::Request.put: new(url, query, options).put",
        "GitHubBub::Request.patch: new(url, query, options).patch",
        "GitHubBub::Request.delete: new(url, query, options).delete",
        "GitHubBub::Request#get: wrap_request do",
        "GitHubBub::Request#head: wrap_request do",
        "GitHubBub::Request#post: wrap_request do",
        "GitHubBub::Request#put: wrap_request do",
        "GitHubBub::Request#patch: wrap_request do",
        "GitHubBub::Request#delete: wrap_request do",
        "GitHubBub::Request#wrap_request: response = RETRIES.times.retry do",
        "GitHubBub::Request#wrap_request: GitHubBub::Response.create(yield)"
      ],
      "lib/git_hub_bub/response.rb" => [
        "GitHubBub::Response.create: new(response.data)",
        "GitHubBub::Response#last_page?: next_page_number > last_page_number",
        "GitHubBub::Response#first_page?: return true if first_url.nil?",
        'GitHubBub::Response#page_number_from_url: params["page"].to_i'
      ]
    stands_on "rrrretry", "lib/rrrretry.rb" => [
      "Enumerable#retry: return yield value",
      "Enumerable#retry: raise  last_exception if last_exception"
    ]
    at_run_time "GitHubBub::Request::RETRIES", guarded: "the booted app gives a gate that is there only where the constant is an Integer above zero, " \
      "so the block of a request runs and its value or its error comes out, and never the false that retry gives for no element"
    at_run_time "GitHubBub::Request::RAISE_ON_FAIL", free: "it decides whether a failed answer raises, and a raise gives no value"
    at_run_time "GitHubBub::Request.before_callbacks", free: "a callback changes the request before it is sent, and no value of a callback is returned"
    observed_by "git_hub_responses_conformance", on: :archives
    assumes "no file of the application gives the methods that this contract reads another body, or changes GitHubBub::Request::RETRIES after the boot"

    RESPONSE = "(*untyped args) -> ::GitHubBub::Response"
    CHECK = "(untyped token) -> (::GitHubBub::Response | false | nil)"
    PAGE = "() -> bool"
    SENT = ["GitHubBub::Request#wrap_request", "GitHubBub::Response.create", "Enumerable#retry"].freeze
    GATE = "retried_requests"

    gives "GitHubBub::<<self#get", RESPONSE, by: ["GitHubBub::<<self#get", "GitHubBub::Request.get", "GitHubBub::Request#get", *SENT], expands: GATE
    gives "GitHubBub::<<self#head", RESPONSE, by: ["GitHubBub::<<self#head", "GitHubBub::Request.head", "GitHubBub::Request#head", *SENT], expands: GATE
    gives "GitHubBub::<<self#post", RESPONSE, by: ["GitHubBub::<<self#post", "GitHubBub::Request.post", "GitHubBub::Request#post", *SENT], expands: GATE
    gives "GitHubBub::<<self#put", RESPONSE, by: ["GitHubBub::<<self#put", "GitHubBub::Request.put", "GitHubBub::Request#put", *SENT], expands: GATE
    gives "GitHubBub::<<self#patch", RESPONSE, by: ["GitHubBub::<<self#patch", "GitHubBub::Request.patch", "GitHubBub::Request#patch", *SENT], expands: GATE
    gives "GitHubBub::<<self#delete", RESPONSE, by: ["GitHubBub::<<self#delete", "GitHubBub::Request.delete", "GitHubBub::Request#delete", *SENT], expands: GATE
    gives "GitHubBub::<<self#valid_token?", CHECK, by: ["GitHubBub::<<self#valid_token?", "GitHubBub::Request.get", "GitHubBub::Request#get", *SENT], expands: GATE
    gives "GitHubBub::Response#last_page?", PAGE, by: ["GitHubBub::Response#last_page?", "GitHubBub::Response#page_number_from_url"]
    gives "GitHubBub::Response#first_page?", PAGE, by: ["GitHubBub::Response#first_page?"]

    # What the conformance must see: the class of what each request gives,
    # what a token check gives for each status, and what a response says of
    # its page for each set of links.
    REQUESTS = %w[get head post put patch delete].to_h { [_1, "GitHubBub::Response"] }.freeze
    TOKENS = { "200" => "GitHubBub::Response", "404" => "false", "500" => "nil" }.freeze
    PAGES = { "no links" => %w[true true], "a next page alone" => %w[false true], "a next page before the last" => %w[false false],
              "a next page behind the last" => %w[true false] }.freeze
    SEEN = { "requests" => REQUESTS, "tokens" => TOKENS, "pages" => PAGES }.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # Lean decides what the conformance saw against the model of retry and
    # of the token check.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "requestsAgree", lean.list(seen.fetch("requests").values.map { kind(_1) }), about: "Each request gave the gem's response."
      lean.decide "tokensAgree", lean.list(seen.fetch("tokens").map { |status, given| lean.tuple(status, kind(given)) }),
        about: "A token check gave a response, false, or nil, as its status says."
    end

    KINDS = { "GitHubBub::Response" => ".response", "false" => ".no", "nil" => ".none" }.freeze
    private_constant :KINDS

    def self.kind(given) = KINDS.fetch(given, ".other")

    def self.examples(probe, _report)
      probe.with(ruby: "module Bub\nend\n", rbs: "module GitHubBub\n  class Response\n  end\nend\nmodule Bub\n  def self.get: #{RESPONSE}\n  def self.valid_token?: #{CHECK}\nend\n")
      probe.accepts 'Bub.get("repos")', as: "::GitHubBub::Response"
      probe.refuses 'Bub.get("repos")', as: "::String"
      probe.accepts 'Bub.valid_token?("token")', as: "::GitHubBub::Response | false | nil"
      probe.refuses 'Bub.valid_token?("token")', as: "bool"
    end
  end
end

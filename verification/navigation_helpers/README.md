# Forms against the types of `link_to` and `button_to` on Rails 8.2

Rails 8.2 defines both in `ActionView::Helpers::NavigationHelper`. `ruby forms.rb DIR` writes 31 shops, one a form. `RUN` in a file gives the class of what `pay` (link_to), `go` (button_to), and `fw` (form_with) return.

The committed shop holds Rails 8.1, so the forms ran in a copy whose Gemfile names each Rails gem by `path:` at rails 439aad5ac9b0 (8.2.0.alpha), with `Sigfactory.infer_types = true`: `sigfactory rbs`, then `RUN` with `bin/rails runner`.

At commit 965bf1a9e743ba250fd01a1eef5f73ae6aedf13b no form has a wrong type. `control`, `nil_name`, `url_open`, `other_capture`, and `other_join` keep all three types, and each call that returns gives a SafeBuffer. A replaced `link_to`, `button_to`, `form_tag`, `form_tag_with_body`, `prevent_content_exfiltration`, `content_tag`, or `tag_builder` takes away the types that read it, on the view, on another class that includes the helper, and after the boot.

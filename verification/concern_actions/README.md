# A concern's method that a callback runs for some actions

`params[:id]` in such a method is a text where the route of each action that the callback runs for holds `:id`. `write.rb` writes one case file for each way in which the method may run in an action without it.

At 00cb8f061 two of 23 are wrong, both on main too for a read in the controller itself: a controller that overrides `process`, and `try` with a name that is put together. Rails was run for four of them: an override of `process_action` or `method_for_action` does not run the callback, since Rails asks `action_name`; the case file therefore holds neither as wrong.

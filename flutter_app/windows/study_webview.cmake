# flutter_inappwebview_windows 0.6 registers user scripts via the CDP page target.
# Out-of-process child frames need WebView2's frame-aware document-created API.
# Adapt only the opt-in caption script. Use a build-local translation unit and
# leave the Pub cache, the JS bridge and every other user script unchanged.
function(monkey_study_webview target)
  get_target_property(plugin_dir ${target} SOURCE_DIR)
  get_target_property(sources ${target} SOURCES)
  set(original "in_app_webview/user_content_controller.cpp")
  set(source_file "${plugin_dir}/${original}")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${source_file}")
  file(READ "${source_file}" unit)
  set(add_anchor "std::string source = userScript->source;")
  set(remove_anchor "nlohmann::json parameters = {\n      {\"identifier\", userScript->id}")
  string(FIND "${unit}" "${add_anchor}" add_position)
  string(FIND "${unit}" "${remove_anchor}" remove_position)
  if(add_position EQUAL -1 OR remove_position EQUAL -1 OR NOT original IN_LIST sources)
    message(WARNING "WebView implementation changed. Check automatic subtitles on Windows.")
    return()
  endif()
  set(add_native [=[
    if ((userScript->groupName == "monkey-captions" || userScript->groupName == "monkey-playback") && webView_ && webView_->webView) {
      auto hr = webView_->webView->AddScriptToExecuteOnDocumentCreated(
        utf8_to_wide(userScript->source).c_str(),
        Callback<ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler>(
          [userScript, completionHandler](HRESULT result, PCWSTR id) -> HRESULT {
            if (SUCCEEDED(result) && id) userScript->id = wide_to_utf8(id);
            if (completionHandler) completionHandler(userScript->id);
            return S_OK;
          }).Get());
      if (SUCCEEDED(hr)) return;
    }
  ]=])
  set(remove_native [=[
    if (userScript->groupName == "monkey-captions" || userScript->groupName == "monkey-playback") {
      if (!userScript->id.empty()) {
        webView_->webView->RemoveScriptToExecuteOnDocumentCreated(utf8_to_wide(userScript->id).c_str());
      }
      if (completionHandler) completionHandler();
      return;
    }
  ]=])
  string(REPLACE "${add_anchor}" "${add_native}\n    ${add_anchor}" unit "${unit}")
  string(REPLACE "${remove_anchor}" "${remove_native}\n    ${remove_anchor}" unit "${unit}")
  string(REPLACE "#include \"" "#include \"${plugin_dir}/in_app_webview/" unit "${unit}")
  set(generated "${CMAKE_CURRENT_BINARY_DIR}/study_user_content_controller.cpp")
  file(GENERATE OUTPUT "${generated}" CONTENT "${unit}")
  list(REMOVE_ITEM sources "${original}")
  list(APPEND sources "${generated}")
  set_property(TARGET ${target} PROPERTY SOURCES "${sources}")
endfunction()

monkey_study_webview(flutter_inappwebview_windows_plugin)

# flutter_inappwebview_windows 0.6 registers the legacy WebView2 request
# filter, which misses requests initiated by cross-origin child frames.
# Extend only the opt-in player. Do not change the shared Pub cache.
function(monkey_player_webview target)
  get_target_property(plugin_dir ${target} SOURCE_DIR)
  get_target_property(sources ${target} SOURCES)
  set(original "in_app_webview/in_app_webview.cpp")
  set(source_file "${plugin_dir}/${original}")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${source_file}")
  file(READ "${source_file}" unit)
  set(anchor [=[failedLog(webView->AddWebResourceRequestedFilter(L"*", COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL));]=])
  set(request_anchor "channelDelegate->shouldInterceptRequest(request, std::move(callback));")
  string(FIND "${unit}" "${anchor}" filter_pos)
  string(FIND "${unit}" "${request_anchor}" request_pos)
  if(filter_pos EQUAL -1 OR request_pos EQUAL -1 OR NOT original IN_LIST sources)
    message(WARNING "WebView implementation changed. Recheck iframe media detection.")
    return()
  endif()
  set(filters [=[
    if (settings->useShouldInterceptRequest) {
      auto frames = webView.try_query<ICoreWebView2_22>();
      if (frames) {
        for (const auto pattern : { L"https://*/*.m3u8*", L"https://*/*.mp4*",
              L"https://*/*.webm*", L"https://*/*.m4v*", L"https://*/*.vtt*", L"https://*/*.srt*" }) {
          failedLog(frames->AddWebResourceRequestedFilterWithRequestSourceKinds(
            pattern, COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL,
            COREWEBVIEW2_WEB_RESOURCE_REQUEST_SOURCE_KINDS_ALL));
        }
      }
    }
  ]=])
  string(REPLACE "${anchor}" "${anchor}\n${filters}" unit "${unit}")
  # Player discovery only needs URL and method, never session headers.
  string(REPLACE "${request_anchor}" "request->headers.reset();\n              ${request_anchor}" unit "${unit}")
  # In 0.6 a declined popup is loaded in the original WebView, even when
  # its URL is about:blank. Still acknowledge and complete the deferral, but
  # never navigate the main frame when our navigation policy is enabled.
  set(popup_anchor "loadUrl(urlRequest);")
  string(FIND "${unit}" "${popup_anchor}" popup_pos)
  string(FIND "${unit}" "${popup_anchor}" last_popup_pos REVERSE)
  if(popup_pos GREATER -1 AND popup_pos EQUAL last_popup_pos)
    string(REPLACE "${popup_anchor}"
      "if (!settings->useShouldOverrideUrlLoading) { loadUrl(urlRequest); }" unit "${unit}")
  else()
    message(WARNING "WebView popup handler changed. Recheck declined window navigation.")
  endif()
  string(REPLACE "#include \"" "#include \"${plugin_dir}/in_app_webview/" unit "${unit}")
  set(init_anchor "std::make_unique<WebViewChannelDelegate>(this, plugin->registrar->messenger());")
  string(FIND "${unit}" "${init_anchor}" init_pos)
  if(init_pos EQUAL -1)
    message(FATAL_ERROR "Check WebView2 download handler after plugin upgrade")
  endif()
  string(REPLACE "namespace flutter_inappwebview_plugin\n{"
    "#include \"${CMAKE_CURRENT_SOURCE_DIR}/player_download.h\"\nnamespace flutter_inappwebview_plugin\n{" unit "${unit}")
  string(REPLACE "${init_anchor}" "${init_anchor}
    if (settings->useOnDownloadStart && settings->useShouldInterceptRequest) {
      monkey::install(webView.get(), plugin->registrar->messenger(), variant_to_string(id));
    }" unit "${unit}")
  set(generated "${CMAKE_CURRENT_BINARY_DIR}/player_webview.cpp")
  file(GENERATE OUTPUT "${generated}" CONTENT "${unit}")
  list(REMOVE_ITEM sources "${original}")
  list(APPEND sources "${generated}")
  set_property(TARGET ${target} PROPERTY SOURCES "${sources}")
endfunction()

monkey_player_webview(flutter_inappwebview_windows_plugin)

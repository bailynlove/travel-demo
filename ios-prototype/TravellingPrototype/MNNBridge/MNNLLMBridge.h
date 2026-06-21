#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Thin Objective-C facade over MNN::Transformer::Llm. Lives in the app target
/// (links MNN.framework). Swift sees this via the bridging header. See #24.
@interface MNNLLMBridge : NSObject

/// `configPath` points at the model dir's `config.json` (Llm::createLLM).
- (instancetype)initWithConfigPath:(NSString *)configPath;

/// Loads weights into the runtime. Returns NO on failure. Blocking — call off main.
- (BOOL)load;

/// Runs one turn. `thinking` toggles Qwen's enable_thinking. Streams decoded text
/// chunks via `onToken` (UTF-8 safe) and returns the full response. Blocking.
- (NSString *)responseFor:(NSString *)prompt
                 thinking:(BOOL)thinking
            maxNewTokens:(NSInteger)maxNewTokens
                  onToken:(void (^_Nullable)(NSString *chunk))onToken;

/// Runs one chat-template turn with native MNN ChatMessages plus jinja context
/// (including tools/tool_choice when present). Each message dictionary carries
/// `role` and `content`; use role `json` for complex raw JSON messages.
- (NSString *)responseForChatMessages:(NSArray<NSDictionary<NSString *, NSString *> *> *)messages
                      jinjaConfigJSON:(NSString *)jinjaConfigJSON
                         maxNewTokens:(NSInteger)maxNewTokens
                              onToken:(void (^_Nullable)(NSString *chunk))onToken;

/// Clears the runtime's KV cache / conversation state. Call between independent
/// turns (the Agent Loop nodes are independent prompts) so memory doesn't
/// accumulate across the 3 heavy nodes and get the app killed. Blocking-ish.
- (void)resetSession;

/// Linked-runtime probe for the #22 status surface.
+ (NSString *)runtimeVersion;

@end

NS_ASSUME_NONNULL_END

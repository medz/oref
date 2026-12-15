# Oref 业务示例

在仓库根目录执行 `dart pub get`。这四个示例都能单独运行，无需 Flutter、账号或外部 API。

## 保存资料时继续编辑

```sh
dart run example/oref_example.dart
```

[ProfileEditor](oref_example.dart) 分别保存输入框和服务端确认的内容。第一次保存提交
`Writer`，请求返回前用户又输入了 `Editor`。第一次请求完成后，按钮会重新启用。
第二次保存完成后，按钮才保持禁用。这里用内存变量模拟已保存的资料。

## 两位编辑同时处理一篇稿件

```sh
dart run example/publish.dart
```

[ArticleEditor](publish.dart) 使用版本号保护发布操作。[本地 HTTP 服务](src/newsroom.dart)
只监听回环地址的随机端口，退出时关闭。另一位编辑修改标题后，用 v1 发布会收到
HTTP 412。重新加载 v2 再发布，原来订阅的文章会更新为 v3。

编辑器用普通 Dart 方法 `_publish` 实现业务逻辑，`Command(_publish)` 会推断完整签名。
如果字段已经声明了类型，也可以使用点简写。

```dart
late final Command<Publication<Article>> publish = .new(_publish);
```

页面可以直接观察执行状态。

```dart
final sending = editor.publish('123', channel: 'tech', notify: false);
print(editor.publish.running.value); // true
final article = await sending;
print(article.channel); // tech
```

`PublishCall` 只扩展匹配签名的 `Command`，并负责 `notify` 的默认值。
同样的签名可以共用这个扩展。只调用一次的复杂签名也可以直接写
`editor.publish.run((send) => send('123', channel: 'tech', notify: false))`。
示例重试时关闭通知，因此本地通知队列为空。没有连接真实推送服务。

## 列表和详情页关注同一作者

```sh
dart run example/follow.dart
```

[Following](follow.dart) 每个会话持有一份作者目录。第一次请求模拟离线，
两个视图先显示已关注，失败后一起回退。联网后两处同时点击，只执行一次写入。
切换账号时创建新的目录。

## 防抖搜索和分页

```sh
dart run example/search.dart
```

[ArticleSearch](search.dart) 每次搜索都创建独立的分页状态，旧请求只能更新旧列表。
演示把默认的 300 毫秒防抖缩短到一个事件循环，使用本地文章目录控制返回顺序。
最终请求记录为 `[Flutter@0, Dart@0, Dart@2]`，最后返回的 Flutter 结果不会覆盖
三条 Dart 结果。输入变化会取消尚未启动的计时器，已发出的请求仍会完成。

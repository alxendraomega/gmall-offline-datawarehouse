# 常见报错与解决记录
## 1. ParseException: cannot recognize input near '<EOF>'
- **原因**：子查询缺少别名，或者括号没有闭合
- **解决**：检查 `from (...)` 后面是否添加别名

## 2. NoSuchMethodError: BinarySortableDeserializeRead.<init>
- **原因**：Spark内置Hive版本和集群Hive版本冲突
- **解决**：配置 `spark.sql.hive.metastore.version`，指定集群Hive版本

## 3. 启动Zookeeper总有一个节点启动失败
- **原因**：node2镜像自带hosts配置为`node2:xxxx`，覆盖了自己配置的node2 ip，读取异常（ping能通）
- **解决**：删除hosts里自带的ip映射

## 4. Windows打包Hive相关Jar包失败
- **原因**：Windows环境打包Hive依赖，缺少相关配置；虚拟机Maven打包容易中断
- **解决**：在虚拟机内使用Maven打包，提前补齐配置文件

## 5. 打包拦截器，服务器读取到旧Jar包（本地看jar时间是最新）
- **原因**：使用FinalShell图形化删除文件，不是`rm`命令删除，缓存残留
- **解决**：使用`rm`命令删除旧jar包，再重新上传

## 6. 执行SQL，Spark任务提交不到YARN
- **原因**：上一个任务执行完毕但是容器没有释放、心跳超时
- **解决**：使用jps找到spark-submit进程，kill掉残留进程

## 7. SSH连上服务器疯狂刷屏 Command 'rt' not found
- **根因**：`~/.bashrc`末尾写了 `source ~/.bashrc`，无限递归加载脚本，反复执行触发报错刷屏
- **解决**：删除文件末尾 `source ~/.bashrc` 这一行

## 8. Kafka分区Leader为none，无法收发消息
- **解决**：删除异常topic，重新指定副本数创建topic，校验分区ISR状态

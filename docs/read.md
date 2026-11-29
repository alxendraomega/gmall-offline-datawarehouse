# GMall 离线数仓项目文档
## 一、项目简介
基于Hadoop + Zookeeper + Kafka + Maxwell + Flume + Spark + Hive 搭建电商离线数仓，实现业务数据、APP埋点日志采集、分层建模、指标计算。
数据分为两类：
1. 业务数据：MySQL订单、用户、商品等，通过Maxwell监听binlog同步到Kafka
2. APP埋点日志：前端点击、曝光日志，通过Flume采集本地日志文件

## 二、整体数据流
1. 模拟业务程序（SpringBoot）
mock.date控制写入MySQL的业务时间，同时生成埋点日志文件
2. 业务链路：MySQL → Maxwell → topic_db
3. 埋点链路：日志文件 → Taildir Flume(file_to_kafka.conf) → topic_log
4. 落地ODS：
- topic_log → Flume(kafka_to_hdfs.conf) → HDFS ODS层 ods_log
- topic_db → Flume(ods_maxwell_kafka_flume.conf) → HDFS ODS层 ods_db
> 两条落地Flume都配置自定义拦截器，解析事件时间，关闭本地时间戳，解决零点漂移

## 三、核心组件说明
1. Maxwell：监听MySQL binlog，同步增量数据；改造版支持mock_date，统一bootstrap全量同步的ts
2. Flume：
- file_to_kafka：采集日志进Kafka，只转发，**不需要拦截器**（无需分区）
- kafka_to_hdfs / ods_maxwell_kafka_flume：消费Kafka落地HDFS，带拦截器
3. 拦截器jar：flume-interceptor，读取json内ts，放到event header，供HDFS路径生成分区

## 五、集群启动顺序
zookeeper → kafka → hdfs → maxwell → file_to_kafka flume → kafka_to_hdfs flume → ods_maxwell_kafka_flume flume

## 六、项目分层
ODS原始数据层 → DWD明细层 → DIM维度层 → DWS汇总层 → ADS应用层

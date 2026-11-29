# 电商数据仓库项目 (E-Commerce Data Warehouse)

基于 Hive on Spark 构建的离线电商数据仓库，采用经典的 **四层架构 (ODS -> DWD -> DWS -> ADS)**。

## 📖 项目简介
本项目基于某电商平台的业务数据，使用 Hive SQL 开发，底层Spark引擎执行数据清洗、转换与汇总。涵盖了用户行为、交易订单、购物车、收藏、优惠券等核心业务线。实现了维度建模、拉链表、以及各类复杂指标的统计。

## 🏗️ 数仓架构
[ODS] -> [DWD] -> [DWS] -> [ADS]

## 📂 目录结构
- sql/: 核心 SQL 脚本（按数仓分层拆分）
- docs/: 项目文档与踩坑记录
- scripts/: 自动化调度与配置参考

## 🚀 快速开始
1. 执行 sql/dim.sql 和 sql/dwd.sql 建立基础表与装载明细数据。
2. 执行 sql/dws.sql 完成各主题的轻度聚合。
3. 执行 sql/ads.sql 生成大屏报表指标。

## 🧱 分层详解
- **ODS 原始数据层**：原样落盘，不清洗，保留原始结构，分区按 `dt` 日期，存储格式 TEXT / JSON
- **DWD 明细层**：清洗、去重、空值过滤、类型转换，关联维表，拆分流，核心是明细事实表；存储 ORC + snappy 压缩
- **DWS 汇总层**：按主题轻度聚合（用户主题、商品主题、订单主题），按维度粒度汇总，减少重复计算
- **ADS 应用层**：报表指标层，面向业务大屏、数据看板，产出日活、GMV、转化率、复购率等业务指标

## 📥 数据源说明
- MySQL业务表分为两类：
  1. **全量表**：使用 DataX 每日定时全量快照同步，直接写入HDFS，落地ODS；适合商品、品类等变化频率低、适合每日全量覆盖的表。
  2. **增量表**：使用 Maxwell 采集，通过 bootstrap 拉取表历史数据，bootstrap完成后自动切换binlog增量监听；历史+增量消息统一写入Kafka，消费落地ODS；适合订单、支付、购物车这类持续产生新增变更的表。
- 用户行为埋点日志：前端埋点日志，Flume采集上报Kafka，写入ODS。

## 🛠️ 技术栈
底层存储：Hadoop(HDFS)、YARN（资源调度）
数仓引擎：Hive on Spark（Hive SQL，执行引擎为Spark）
数据采集：DataX（全量表每日快照同步）、Maxwell（增量表bootstrap历史全量 + binlog增量）、Flume（前端埋点日志采集）、Kafka、Zookeeper
存储格式：ORC + Snappy 压缩
元数据：Hive Metastore

## ✨ 项目亮点
1. 采用 Hive on Spark 架构：使用Hive SQL开发，底层Spark引擎计算，兼顾开发便捷性与计算性能。
2. 分表选型采集方案：区分全量表、增量表。全量表用DataX每日快照覆盖；增量表用Maxwell bootstrap+binlog一体化同步，同一条Kafka主题承载历史与增量数据，消费逻辑统一。
3. 拉链表实现SCD2缓慢变化维，保存用户、商品维度历史快照。
4. ORC列式存储+Snappy压缩，配合Hive分区裁剪，提升查询效率、节省存储。

## ⚙️ 前置环境
- Hadoop、YARN、Hive、Spark 集群部署完成，版本匹配
- Hive已配置好Spark作为执行引擎（hive-site.xml 配置 hive.execution.engine=spark）
- 采集组件就绪：Maxwell、DataX、Kafka、Flume、Zookeeper
- MySQL账号权限：DataX需要select权限；Maxwell需要select、replication slave、replication client权限，支持bootstrap
- Hive库已创建，HDFS、YARN权限正常，集群时间同步



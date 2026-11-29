
-- =========================================================================
-- 明细层 (DWD层)：共 10 张表，记录最细粒度的业务事实，通常做宽表化退维处理
-- =========================================================================

-- =================【1. 交易域 (Trade)】=================

-- 【表1: dwd_trade_order_detail_inc 订单明细事实表（增量）】
-- 记载数据：用户下单时的每一个商品(SKU)明细流水。
drop table if exists dwd.dwd_trade_order_detail_inc;
create external table if not exists dwd.dwd_trade_order_detail_inc (
    id string, sku_id string comment '商品id', order_price decimal(16,2) comment '订单初始价格', sku_num bigint comment '商品数量',
    create_time string comment '订单创建时间', split_total_amount decimal(16,2) comment '实际支付', split_activity_amount decimal(16,2) comment '活动减免',
    split_coupon_amount decimal(16,2) comment '优惠卷减免', order_id string comment '订单总id', date_id string comment '创建日期',
    user_id string comment '用户id', province_id string comment '省份id', coupon_id string comment '优惠卷id',
    activity_id string comment '活动id', activity_rule_id string comment '活动规则id'
) partitioned by (dt string) stored as orc location '/warehouse/gmall/dwd/dwd_trade_order_detail' tblproperties ('orc.compress'='snappy');

with oi as (
    select data.id,data.user_id,data.province_id from ods.ods_order_info_inc where type='bootstrap-insert' and dt='2022-06-08'
),
od as (
    select data.id ,data.order_id,data.sku_id,data.order_price,data.sku_num, data.create_time,data.split_total_amount, data.split_activity_amount,data.split_coupon_amount
    from ods.ods_order_detail_inc where type='bootstrap-insert' and dt='2022-06-08'and data.id is not null
),
oda as (
    select data.activity_id,data.activity_rule_id,data.order_detail_id from ods.ods_order_detail_activity_inc where type='bootstrap-insert' and dt='2022-06-08'
),
odc as (
    select  data.coupon_id,data.order_detail_id from ods.ods_order_detail_coupon_inc where type='bootstrap-insert' and dt='2022-06-08'
)
insert overwrite table dwd.dwd_trade_order_detail_inc partition(dt='2022-06-08')
select od.id,od.sku_id,od.order_price,od.sku_num,od.create_time,
       od.split_total_amount,od.split_activity_amount, od.split_coupon_amount,od.order_id,
       date_format(od.create_time,'yyyy-MM-dd'), oi.user_id,oi.province_id,odc.coupon_id, oda.activity_id,oda.activity_rule_id
from od left join oi on od.order_id=oi.id
left join oda on od.id=oda.order_detail_id
left join odc on odc.order_detail_id=od.id;


-- 【表2: dwd_trade_pay_detail_suc_inc 支付成功事实表（增量）】
-- 记载数据：订单支付成功（状态1602）的商品明细流水。
drop table if exists dwd.dwd_trade_pay_detail_suc_inc;
create external table if not exists dwd.dwd_trade_pay_detail_suc_inc (
    id string, sku_id string comment '商品id', order_price decimal(16,2) comment '订单初始价格', sku_num bigint comment '商品数量',
    split_total_amount decimal(16,2) comment '实际支付', split_activity_amount decimal(16,2) comment '活动减免',
    split_coupon_amount decimal(16,2) comment '优惠卷减免', order_id string comment '订单总id', date_id string comment '回拨日期',
    user_id string comment '用户id', payment_type string comment '支付类型符', payment_type_name string comment '支付类型',
    callback_time string comment '收到支付时间', province_id string comment '省份id', coupon_id string comment '优惠卷id',
    activity_id string comment '活动id', activity_rule_id string comment '活动规则id'
) partitioned by (dt string) stored as orc location '/warehouse/gmall/dwd/dwd_trade_pay_detail_suc_inc' tblproperties ('orc.compress'='snappy');

with oi as (
    select data.id,data.user_id,data.province_id from ods.ods_order_info_inc where type='bootstrap-insert' and dt='2022-06-08'
),
od as (
    select data.id ,data.order_id,data.sku_id,data.order_price,data.sku_num, data.create_time,data.split_total_amount, data.split_activity_amount,data.split_coupon_amount from ods.ods_order_detail_inc where type='bootstrap-insert' and dt='2022-06-08'and data.id is not null
),
oda as (
    select data.activity_id,data.activity_rule_id,data.order_detail_id from ods.ods_order_detail_activity_inc where type= 'bootstrap-insert' and dt='2022-06-08'
),
odc as (
    select  data.coupon_id,data.order_detail_id from ods.ods_order_detail_coupon_inc where type= 'bootstrap-insert' and dt='2022-06-08'
),
pi as(
    select data.payment_type ,data.callback_time,data.order_id,data.payment_status from ods.ods_payment_info_inc where type= 'bootstrap-insert' and dt='2022-06-08' and data.payment_status='1602'
),
bd as (
    select dic_code,dic_name,parent_code from ods.ods_base_dic_full where dt='2022-06-08'and parent_code='11'
)
insert overwrite table dwd.dwd_trade_pay_detail_suc_inc partition(dt='2022-06-08')
select od.id,od.sku_id,od.order_price,od.sku_num, od.split_total_amount,od.split_activity_amount, od.split_coupon_amount,od.order_id,
       date_format(pi.callback_time,'yyyy-MM-dd'), oi.user_id,pi.payment_type ,bd.dic_name, pi.callback_time,oi.province_id,odc.coupon_id, oda.activity_id,oda.activity_rule_id
from od left join oi on od.order_id=oi.id
left join oda on od.id=oda.order_detail_id
left join odc on odc.order_detail_id=od.id
join pi on od.order_id=pi.order_id
left join bd on bd.dic_code=pi.payment_type;


-- 【表3: dwd_trade_cart_full 购物车全量事实表】
-- 记载数据：用户当前购物车中尚未下单的商品快照 (is_ordered='0')。
create external table if not exists dwd.dwd_trade_cart_full (
    id string comment '购物车id', user_id string comment '用户id', sku_id string comment '商品id',
    cart_price decimal(16,2) comment '购物车价格', sku_num bigint comment '商品数量', sku_name string comment '商品名称'
) partitioned by (dt string) stored as orc location '/warehouse/gmall/dwd/dwd_trade_cart_full' tblproperties ('orc.compress'='snappy');

insert overwrite table  dwd.dwd_trade_cart_full partition (dt='2022-06-08')
select id,user_id,sku_id,cart_price,sku_num,sku_name from ods.ods_cart_info_full
where dt='2022-06-08' and id is not null and is_ordered='0';


-- 【表4: dwd_trade_cart_inc 购物车增量事实表】
-- 记载数据：用户每天的加购行为流水。针对 update 操作计算的是净增减量。
CREATE TABLE IF NOT EXISTS dwd.dwd_trade_cart_inc (
    id STRING COMMENT '购物车记录ID', user_id STRING COMMENT '用户ID', sku_id STRING COMMENT '商品SKU ID',
    cart_price DECIMAL(16,2) COMMENT '加购时单价', sku_num BIGINT COMMENT '购买数量', is_checked STRING COMMENT '是否选中',
    create_time STRING COMMENT '加购时间', is_ordered STRING COMMENT '是否已下单', order_time STRING COMMENT '下单时间'
) COMMENT '购物车事实表（增量）' PARTITIONED BY (dt STRING COMMENT '分区日期') STORED AS ORC
LOCATION '/warehouse/gmall/dwd/dwd_trade_cart_inc/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dwd.dwd_trade_cart_inc partition(dt)
select
    data.id as id, data.user_id as user_id, data.sku_id as sku_id,
    cast(data.cart_price as decimal(16,2)) as cart_price,
    cast(data.sku_num as bigint) as sku_num, data.is_checked as is_checked, data.create_time as create_time,
    data.is_ordered as is_ordered, data.order_time as order_time, date_format(data.create_time, 'yyyy-MM-dd') as dt
from ods.ods_cart_info_inc
where dt='2022-06-08' and type='bootstrap-insert' and data.id is not null;

insert overwrite table dwd.dwd_trade_cart_inc partition(dt='2022-06-09')
select
    data.id as id, data.user_id as user_id, data.sku_id as sku_id, cast(data.cart_price as decimal(16,2)) as cart_price,
    case when type = 'insert' then cast(data.sku_num as bigint)
         when type = 'update' then cast(data.sku_num as bigint) - cast(old['sku_num'] as bigint)
         else 0 end as sku_num,
    data.is_checked, data.create_time, data.is_ordered, data.order_time
from ods.ods_cart_info_inc
where dt='2022-06-09' and type in ('insert', 'update') and data.id is not null;


-- 【表5: dwd_trade_trade_flow_acc 交易流程累积事实表】
-- 记载数据：记录订单从下单、支付到收货的全流程时间节点。未完成流程的放在 9999-12-31 分区。
drop table if exists dwd.dwd_trade_trade_flow_acc;
create external table if not exists dwd.dwd_trade_trade_flow_acc (
    order_id string comment '订单id', order_time string comment '下单时间', order_date string comment '下单日期',
    callback_time string comment '订单完成时间', callback_date string comment '订单完成日期', receive_date string comment  '收货日期',
    receive_time string comment '收货时间', user_id string comment '用户id', province_id string comment '省id',
    original_total_amount decimal(16,2) comment '订单初始价格', total_amount decimal(16,2) comment '实际支付',
    activity_reduce_amount decimal(16,2) comment '活动减免', coupon_reduce_amount decimal(16,2) comment '优惠卷减免'
) partitioned by (dt string) stored as orc location '/warehouse/gmall/dwd/dwd_trade_trade_flow_acc/' tblproperties ('orc.compress'='snappy');

with oi as(
    select data.id, data.create_time, data.user_id, data.province_id, data.original_total_amount, data.total_amount, data.activity_reduce_amount, data.coupon_reduce_amount,data.order_status
    from ods.ods_order_info_inc where type='bootstrap-insert' and dt='2022-06-08' and data.id is not null
),
pi as (
    select data.order_id, data.callback_time as callback_time from ods.ods_payment_info_inc where type='bootstrap-insert' and dt='2022-06-08'and data.callback_time is not null
),
osl as (
    select data.order_id, data.create_time,data.order_status from ods.ods_order_status_log_inc where type='bootstrap-insert' and dt=('2022-06-08') and data.order_status='1004'
)
insert overwrite table dwd.dwd_trade_trade_flow_acc partition (dt)
select oi.id, oi.create_time, if(oi.create_time is null, null, date_format(oi.create_time,'yyyy-MM-dd')) as order_date,
    pi.callback_time, if(pi.callback_time is null, null, date_format(pi.callback_time,'yyyy-MM-dd')) as callback_date,
    if(osl.create_time is null, null, date_format(osl.create_time,'yyyy-MM-dd')) as receive_date, osl.create_time as receive_time,
    oi.user_id, oi.province_id, oi.original_total_amount, oi.total_amount, oi.activity_reduce_amount, oi.coupon_reduce_amount,
    nvl(date_format(osl.create_time,'yyyy-MM-dd'),'9999-12-31') as dt
from oi left join pi on pi.order_id = oi.id left join osl on oi.id = osl.order_id;


-- =================【2. 工具/互动/流量/用户域】=================

-- 【表6: dwd_tool_coupon_used_inc 优惠卷使用流水事实表】
-- 记载数据：用户优惠券被使用（核销）的流水记录。
CREATE TABLE IF NOT EXISTS dwd.dwd_tool_coupon_used_inc (
    id STRING COMMENT '优惠券领用记录ID', coupon_id STRING COMMENT '优惠券ID', user_id STRING COMMENT '用户ID', order_id STRING COMMENT '订单ID',
    coupon_status STRING COMMENT '优惠券状态(1403已使用)', get_time STRING COMMENT '领取时间', using_time STRING COMMENT '使用中(锁定)时间',
    used_time STRING COMMENT '已使用(核销)时间', expire_time STRING COMMENT '过期时间', create_time STRING COMMENT '创建时间', date_id STRING COMMENT '核销日期'
) COMMENT '工具域-优惠卷使用流水事实表（增量）' PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dwd/dwd_tool_coupon_used_inc/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dwd.dwd_tool_coupon_used_inc partition(dt='2022-06-08')
select
    data.id as id, data.coupon_id as coupon_id, data.user_id as user_id, data.order_id as order_id, data.coupon_status as coupon_status,
    data.get_time as get_time, data.using_time as using_time, data.used_time as used_time, data.expire_time as expire_time,
    data.create_time as create_time, date_format(data.used_time, 'yyyy-MM-dd') as date_id
from ods.ods_coupon_use_inc
where dt='2022-06-08' and type='bootstrap-insert' and data.id is not null and data.used_time is not null;


-- 【表7: dwd_interaction_favour_inc 收藏事实表】
-- 记载数据：用户收藏/取消收藏商品的动作流水。
CREATE TABLE IF NOT EXISTS dwd.dwd_interaction_favour_inc (
    id STRING COMMENT '收藏记录ID', user_id STRING COMMENT '用户ID', sku_id STRING COMMENT '商品SKU ID', spu_id STRING COMMENT '商品SPU ID',
    is_cancel STRING COMMENT '是否取消收藏 (0未取消, 1已取消)', create_time STRING COMMENT '收藏创建时间', date_id STRING COMMENT '收藏日期ID'
) COMMENT '互动域-收藏事实表（增量）' PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dwd/dwd_interaction_favour_inc/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dwd.dwd_interaction_favour_inc partition(dt='2022-06-08')
select
    data.id as id, data.user_id as user_id, data.sku_id as sku_id, data.spu_id as spu_id, data.is_cancel as is_cancel, data.create_time as create_time, date_format(data.create_time, 'yyyy-MM-dd') as date_id
from ods.ods_favor_info_inc
where dt='2022-06-08' and type='bootstrap-insert' and data.id is not null;


-- 【表8: dwd_traffic_page_view_inc 页面浏览事实表】
-- 记载数据：用户/设备每一次的页面访问日志（PV），包含设备信息和停留时长。
CREATE TABLE IF NOT EXISTS dwd.dwd_traffic_page_view_inc (
    mid STRING COMMENT '设备ID', user_id STRING COMMENT '用户ID', province_id STRING COMMENT '省份ID', brand STRING COMMENT '手机品牌', channel STRING COMMENT '渠道',
    is_new STRING COMMENT '是否新用户', model STRING COMMENT '手机型号', os STRING COMMENT '操作系统', sid STRING COMMENT '会话ID', vc STRING COMMENT '版本号',
    page_id STRING COMMENT '页面ID', during_time BIGINT COMMENT '停留时长(毫秒)', item STRING COMMENT '商品ID', item_type STRING COMMENT '商品类型',
    last_page_id STRING COMMENT '上一页ID', from_pos_id STRING COMMENT '点击位置ID', from_pos_seq STRING COMMENT '点击位置序号', refer_id STRING COMMENT '来源ID',
    visit_time STRING COMMENT '访问时间', date_id STRING COMMENT '访问日期'
) COMMENT '流量域-浏览页面事实表（增量）' PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dwd/dwd_traffic_page_log_inc/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dwd.dwd_traffic_page_view_inc partition(dt='2022-06-08')
select common.mid as mid, common.uid as user_id, common.ar as province_id, common.ba as brand, common.ch as channel, common.is_new as is_new, common.md as model, common.os as os, common.sid as sid, common.vc as vc,
    page.page_id as page_id, cast(page.during_time as bigint) as during_time, page.item as item, page.item_type as item_type, page.last_page_id as last_page_id, page.from_pos_id as from_pos_id, page.from_pos_seq as from_pos_seq, page.refer_id as refer_id,
    date_format(from_utc_timestamp(cast(ts / 1000 as bigint), 'GMT+8'), 'yyyy-MM-dd HH:mm:ss') as visit_time,
    date_format(from_utc_timestamp(cast(ts / 1000 as bigint), 'GMT+8'), 'yyyy-MM-dd') as date_id
from ods.ods_log_inc where dt='2022-06-08'and page.page_id is not null and page is not null;


-- 【表9: dwd_user_register_inc 用户注册事实表】
-- 记载数据：新用户注册流水，并关联注册时的设备与渠道信息（取注册首条日志）。
CREATE TABLE IF NOT EXISTS dwd.dwd_user_register_inc (
    user_id STRING COMMENT '用户ID', create_time STRING COMMENT '注册时间', province_id STRING COMMENT '省份ID', brand STRING COMMENT '手机品牌',
    channel STRING COMMENT '渠道', model STRING COMMENT '手机型号', os STRING COMMENT '操作系统', mid STRING COMMENT '设备ID', sid STRING COMMENT '会话ID', date_id STRING COMMENT '注册日期'
) COMMENT '用户域-用户注册事实表（增量）' PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dwd/dwd_user_register_inc/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dwd.dwd_user_register_inc partition(dt)
select
    u.id as user_id, u.create_time as create_time, l.ar as province_id, l.ba as brand, l.ch as channel, l.md as model, l.os as os, l.mid as mid, l.sid as sid, date_format(u.create_time, 'yyyy-MM-dd') as date_id,
    date_format(u.create_time, 'yyyy-MM-dd') as dt
from ( select data.id, data.create_time from ods.ods_user_info_inc where dt='2022-06-08' and type='bootstrap-insert' and data.id is not null ) u
left join (
    select uid, ar, ba, ch, md, os, mid, sid from (
        select common.uid, common.ar, common.ba, common.ch, common.md, common.os, common.mid, common.sid, row_number() over(partition by common.uid order by ts ) as rn
        from ods.ods_log_inc where dt='2022-06-08' and page.page_id = 'register' and common.uid is not null
    ) tmp where rn = 1
) l on u.id = l.uid;


-- 【表10: dwd_user_login_inc 用户登录事实表】
-- 记载数据：用户登录流水，利用 row_number 取每个 Session 的首次访问作为登录记录。
CREATE TABLE IF NOT EXISTS dwd.dwd_user_login_inc (
    user_id STRING COMMENT '用户ID', mid STRING COMMENT '设备ID', sid STRING COMMENT '会话ID', province_id STRING COMMENT '省份ID', brand STRING COMMENT '手机品牌',
    channel STRING COMMENT '渠道', model STRING COMMENT '手机型号', os STRING COMMENT '操作系统', version_code STRING COMMENT '版本号', is_new STRING COMMENT '是否新用户',
    page_id STRING COMMENT '登录页面ID', during_time BIGINT COMMENT '停留时长(毫秒)', item STRING COMMENT '商品ID', item_type STRING COMMENT '商品类型',
    last_page_id STRING COMMENT '上一页ID', from_pos_id STRING COMMENT '点击位置ID', from_pos_seq STRING COMMENT '点击位置序号', refer_id STRING COMMENT '来源ID',
    login_time STRING COMMENT '登录时间', date_id STRING COMMENT '登录日期'
) COMMENT '用户域-用户登录事实表（增量）' PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dwd/dwd_user_login_inc/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dwd.dwd_user_login_inc partition(dt='2022-06-08')
select
    uid as user_id, mid, sid, ar as province_id, ba as brand, ch as channel, md as model, os, vc as version_code, is_new,
    page_id, cast(during_time as bigint) as during_time, item, item_type, last_page_id, from_pos_id, from_pos_seq, refer_id, login_time, date_id
from (
    select
        common.uid as uid, common.mid as mid, common.sid as sid, common.ar as ar, common.ba as ba, common.ch as ch, common.md as md, common.os as os, common.vc as vc, common.is_new as is_new,
        page.page_id as page_id, page.during_time as during_time, page.item as item
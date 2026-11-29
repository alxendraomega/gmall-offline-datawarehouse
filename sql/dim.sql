
-- =========================================================================
-- 维度层 (DIM层)：记录各业务实体的属性信息，通常采用拉链表或每日全量快照
-- =========================================================================

-- =================【表1: dim_sku_full1 商品维度全量表】=================
-- 记载数据：商品SKU的基础信息（价格、重量、名称）、关联的SPU名、品牌名、一二三级品类名。
-- 包含复杂类型：销售属性(sale_attr_values)、商品属性(attr_values)。
drop table if exists dim.dim_sku_full1;
create external table if not exists dim.dim_sku_full1(
    id string ,
    price decimal(16,2) comment '商品价格',
    sku_name string comment '商品名',
    weight decimal(16,2) comment '商品重量',
    is_sale string comment '是否上架',
    create_time string comment '创建时间',
    sale_attr_values array<struct<sale_attr_value_id:string,sale_attr_value_name:string,
    sale_attr_id:string,sale_attr_name:string>> comment '销售属性',
    spu_name string comment '商品种类名',
    attr_values array<struct<attr_id:string,value_id:string,attr_name:string,value_name:string>>
    comment '商品属性',
    tm_name string comment '商标',
    category3_name string comment '三级商品名',
    category2_name string comment '二级商品名',
    category1_name string comment '一级商品名',
    category3_id string,
    category2_id string,
    category1_id string,
    tm_id string,
    spu_id string
)partitioned by (dt string)
stored as orc
location '/warehouse/gmall/dim/dim_sku_full1/'
tblproperties ('orc.compress'='snappy');

with sku as (
    select id,spu_id,price,sku_name,weight,tm_id,category3_id,is_sale,create_time from ods.ods_sku_info_full
    where dt='2022-06-08' and id is not null and id!=''
),
spu as (select id,spu_name from ods.ods_spu_info_full where dt='2022-06-08'),
sav as ( select sku_id,collect_set(named_struct('attr_id', attr_id, 'value_id', value_id, 'attr_name', attr_name, 'value_name', value_name)) attr_values
         from ods.ods_sku_attr_value_full where dt='2022-06-08' group by sku_id),
ssav as ( select sku_id,collect_set(named_struct('sale_attr_value_id',sale_attr_value_id, 'sale_attr_value_name',sale_attr_value_name, 'sale_attr_id',sale_attr_id, 'sale_attr_name',sale_attr_name)) as sale_attr_values
          from ods.ods_sku_sale_attr_value_full where dt='2022-06-08' group by sku_id),
c3 as ( select id,name,category2_id from ods.ods_base_category3_full where dt='2022-06-08'),
c2 as ( select id,name,category1_id from ods.ods_base_category2_full where dt='2022-06-08'),
c1 as ( select id,name from ods.ods_base_category1_full where dt='2022-06-08'),
tm as ( select id,tm_name from ods.ods_base_trademark_full where dt='2022-06-08')
insert overwrite table dim.dim_sku_full1 partition (dt='2022-06-08')
select sku.id,sku.price,sku.sku_name,sku.weight,sku.is_sale,sku.create_time,
       ssav.sale_attr_values,spu.spu_name,sav.attr_values,
       tm.tm_name,c3.name ,c2.name ,c1.name ,
       sku.category3_id ,c2.id ,c1.id ,sku.tm_id ,sku.spu_id
from sku left join spu on sku.spu_id=spu.id
left join sav on sku.id=sav.sku_id
left join ssav on sku.id=ssav.sku_id
left join c3 on sku.category3_id=c3.id
left join c2 on c3.category2_id=c2.id
left join c1 on c2.category1_id=c1.id
left join tm on sku.tm_id=tm.id;


-- =================【表2: dim_user_zip1 用户维度拉链表】=================
-- 记载数据：用户的基础信息及生命周期。带有 start_date 和 end_date。
-- 业务核心：记录用户信息的变化历史。9999-12-31 代表当前最新状态。
-- 数据脱敏：对手机号(phone_num)和邮箱(email)做了正则匹配与星号脱敏。
drop table dim.dim_user_zip1;
create external table if not exists dim.dim_user_zip1(
    id string ,
    name string comment '姓名',
    phone_num string comment '手机号',
    email string comment '邮箱',
    user_level string comment '用户等级',
    birthday string comment '生日',
    gender string comment '性别',
    create_time string comment '创建时间',
    operate_time string comment '操作时间',
    start_date string ,
    end_date string
)partitioned by (dt string)
stored as orc
location '/warehouse/gmall/dim/dim_sku_full/'
tblproperties ('orc'='snappy');

-- 初始装载 9999-12-31 分区
insert overwrite table dim.dim_user_zip1 partition (dt='9999-12-31')
select data.id,
       concat(substr(data.name,1,1),'*') name,
       if(data.phone_num regexp '^13[0-9]|14[01456879]|15[0-35-9]|16[2567]|17[0-8]|18[0-9]|19[0-35-9]\\d{8}$',concat(substr(data.phone_num,1,3),'*'),null) phone_num ,
       if(data.email regexp '^[a-zA-Z0-9_-]+@[a-zA-Z0-9-]+(\\.[a-zA-Z0-9_-]+)+$',concat('*@',split(data.email,'@')[1]),null) email,
       data.user_level, data.birthday, data.gender, data.create_time, data.operate_time,
       '2022-06-08' start_date, '9999-12-31' end_date
from ods.ods_user_info_inc
where dt='2022-06-08'and type='bootstrap-insert'and data.id is not null and data.id!='';

-- 每日增量更新拉链表逻辑
set hive.exec.dynamic.partition.mode=nonstrict;
insert overwrite table dim.dim_user_zip1 partition (dt)
select id, name, phone_num, email, user_level, birthday,
       gender, create_time, operate_time, start_date,
       if(rn1=2,date_sub('2022-06-09',1),'9999-12-31') end_date,
       if(rn1=1,'9999-12-31',date_sub('2022-06-09',1)) dt
from(
    select id, name, phone_num, email, user_level, birthday, gender, create_time, operate_time, start_date, end_date,
           row_number() over (partition by id order by start_date desc ) rn1
    from(
        select id, name, phone_num, email, user_level, birthday, gender, create_time, operate_time, start_date, end_date
        from dim.dim_user_zip1 where dt='9999-12-31'
        union
        select id, concat(substr(name,1,1),'*') name,
               if(phone_num regexp '^13[0-9]|14[01456879]|15[0-35-9]|16[2567]|17[0-8]|18[0-9]|19[0-35-9]\\d{8}$',concat(substr(phone_num,1,3),'*'),0) phone_num,
               if(email regexp '^[a-zA-Z0-9_-]+@[a-zA-Z0-9-]+(\\.[a-zA-Z0-9_-]+)+$',concat('*@',split(email,'@')[1]),0) email,
               user_level, birthday, gender, create_time, operate_time,
               '2022-06-09' start_date, '9999-12-31' end_date
        from(
            select data.id, data.name, data.phone_num, data.email, data.user_level, data.birthday, data.gender, data.create_time, data.operate_time,
                   row_number() over (partition by data.id order by data.create_time desc ) rn
            from ods.ods_user_info_inc where dt='2022-06-09'
        )t1 where rn=1
    )t2
)t3;


-- =================【表3: dim_coupon_full 优惠券维度表】=================
-- 记载数据：优惠券的规则（满减门槛、折扣率）、适用范围、有效期等。
-- 业务逻辑：关联了 ODS 字典表，将 coupon_type 和 range_type 的 code 转为中文名称。
CREATE TABLE IF NOT EXISTS dim.dim_coupon_full (
    id                  STRING          COMMENT '优惠券ID',
    coupon_name         STRING          COMMENT '优惠券名称',
    coupon_type_code    STRING          COMMENT '优惠券类型编码',
    coupon_type_name    STRING          COMMENT '优惠券类型名称',
    condition_amount    DECIMAL(16,2)   COMMENT '满减金额门槛',
    condition_num       BIGINT          COMMENT '满减件数门槛',
    activity_id         STRING          COMMENT '活动ID',
    benefit_amount      DECIMAL(16,2)   COMMENT '优惠金额',
    benefit_discount    DECIMAL(16,2)   COMMENT '折扣率',
    benefit_rule        STRING          COMMENT '优惠规则描述',
    create_time         STRING          COMMENT '创建时间',
    range_type_code     STRING          COMMENT '适用范围编码',
    range_type_name     STRING          COMMENT '适用范围名称',
    limit_num           BIGINT          COMMENT '每人限领数量',
    taken_count         BIGINT          COMMENT '已领取数量',
    start_time          STRING          COMMENT '开始时间',
    end_time            STRING          COMMENT '结束时间',
    operate_time        STRING          COMMENT '修改时间',
    expire_time         STRING          COMMENT '过期时间'
)
COMMENT '优惠券维度表'
PARTITIONED BY (dt STRING COMMENT '统计日期')
STORED AS ORC
LOCATION '/warehouse/gmall/dim/dim_coupon_full/'
TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dim.dim_coupon_full partition(dt='2022-06-08')
select
    ci.id, ci.coupon_name, ci.coupon_type as coupon_type_code, dic1.dic_name as coupon_type_name,
    ci.condition_amount, ci.condition_num, ci.activity_id, ci.benefit_amount, ci.benefit_discount,
    case when ci.coupon_type = '3201' then concat('满', ci.condition_amount, '元减', ci.benefit_amount, '元')
         when ci.coupon_type = '3202' then concat('满', ci.condition_num, '件打', ci.benefit_discount, '折')
         when ci.coupon_type = '3203' then concat('满', ci.condition_amount, '元减', ci.benefit_discount, '折')
         else null end as benefit_rule,
    ci.create_time, ci.range_type as range_type_code, dic2.dic_name as range_type_name,
    ci.limit_num, ci.taken_count, ci.start_time, ci.end_time, ci.operate_time, ci.expire_time
from ods.ods_coupon_info_full ci
left join (select dic_code, dic_name from ods.ods_base_dic_full where dt='2022-06-08') dic1 on ci.coupon_type = dic1.dic_code
left join (select dic_code, dic_name from ods.ods_base_dic_full where dt='2022-06-08') dic2 on ci.range_type = dic2.dic_code
where ci.dt='2022-06-08';
8.3 活动维度表
1）建表语句
DROP TABLE IF EXISTS dim_activity_full;
CREATE EXTERNAL TABLE dim_activity_full
(
    `activity_rule_id`   STRING COMMENT '活动规则ID',
    `activity_id`         STRING COMMENT '活动ID',
    `activity_name`       STRING COMMENT '活动名称',
    `activity_type_code` STRING COMMENT '活动类型编码',
    `activity_type_name` STRING COMMENT '活动类型名称',
    `activity_desc`       STRING COMMENT '活动描述',
    `start_time`           STRING COMMENT '开始时间',
    `end_time`             STRING COMMENT '结束时间',
    `create_time`          STRING COMMENT '创建时间',
    `condition_amount`    DECIMAL(16, 2) COMMENT '满减金额',
    `condition_num`       BIGINT COMMENT '满减件数',
    `benefit_amount`      DECIMAL(16, 2) COMMENT '优惠金额',
    `benefit_discount`   DECIMAL(16, 2) COMMENT '优惠折扣',
    `benefit_rule`        STRING COMMENT '优惠规则',
    `benefit_level`       STRING COMMENT '优惠级别'
) COMMENT '活动维度表'
    PARTITIONED BY (`dt` STRING)
    STORED AS ORC
    LOCATION '/warehouse/gmall/dim/dim_activity_full/'
    TBLPROPERTIES ('orc.compress' = 'snappy');
insert overwrite table dim_activity_full partition(dt='2022-06-08')
select
    rule.id,
    info.id,
    activity_name,
    rule.activity_type,
    dic.dic_name,
    activity_desc,
    start_time,
    end_time,
    create_time,
    condition_amount,
    condition_num,
    benefit_amount,
    benefit_discount,
    case rule.activity_type
        when '3101' then concat('满',condition_amount,'元减',benefit_amount,'元')
        when '3102' then concat('满',condition_num,'件打', benefit_discount,' 折')
        when '3103' then concat('打', benefit_discount,'折')
    end benefit_rule,
    benefit_level
from
(
    select
        id,
        activity_id,
        activity_type,
        condition_amount,
        condition_num,
        benefit_amount,
        benefit_discount,
        benefit_level
    from ods_activity_rule_full
    where dt='2022-06-08'
)rule
left join
(
    select
        id,
        activity_name,
        activity_type,
        activity_desc,
        start_time,
        end_time,
        create_time
    from ods_activity_info_full
    where dt='2022-06-08'
)info
on rule.activity_id=info.id
left join
(
    select
        dic_code,
        dic_name
    from ods_base_dic_full
    where dt='2022-06-08'
    and parent_code='31'
)dic
on rule.activity_type=dic.dic_code;
8.4 地区维度表
1）建表语句
DROP TABLE IF EXISTS dim_province_full;
CREATE EXTERNAL TABLE dim_province_full
(
    `id`              STRING COMMENT '省份ID',
    `province_name` STRING COMMENT '省份名称',
    `area_code`     STRING COMMENT '地区编码',
    `iso_code`      STRING COMMENT '旧版国际标准地区编码，供可视化使用',
    `iso_3166_2`    STRING COMMENT '新版国际标准地区编码，供可视化使用',
    `region_id`     STRING COMMENT '地区ID',
    `region_name`   STRING COMMENT '地区名称'
) COMMENT '地区维度表'
    PARTITIONED BY (`dt` STRING)
    STORED AS ORC
    LOCATION '/warehouse/gmall/dim/dim_province_full/'
    TBLPROPERTIES ('orc.compress' = 'snappy');
    insert overwrite table dim_province_full partition(dt='2022-06-08')
select
    province.id,
    province.name,
    province.area_code,
    province.iso_code,
    province.iso_3166_2,
    region_id,
    region_name
from
(
    select
        id,
        name,
        region_id,
        area_code,
        iso_code,
        iso_3166_2
    from ods_base_province_full
    where dt='2022-06-08'
)province
left join
(
    select
        id,
        region_name
    from ods_base_region_full
    where dt='2022-06-08'
)region
on province.region_id=region.id;
8.5 营销坑位维度表
1）建表语句
DROP TABLE IF EXISTS dim_promotion_pos_full;
CREATE EXTERNAL TABLE dim_promotion_pos_full
(
    `id`                 STRING COMMENT '营销坑位ID',
    `pos_location`     STRING COMMENT '营销坑位位置',
    `pos_type`          STRING COMMENT '营销坑位类型 ',
    `promotion_type`   STRING COMMENT '营销类型',
    `create_time`       STRING COMMENT '创建时间',
    `operate_time`      STRING COMMENT '修改时间'
) COMMENT '营销坑位维度表'
    PARTITIONED BY (`dt` STRING)
    STORED AS ORC
    LOCATION '/warehouse/gmall/dim/dim_promotion_pos_full/'
    TBLPROPERTIES ('orc.compress' = 'snappy');
    insert overwrite table dim_promotion_pos_full partition(dt='2022-06-08')
select
    `id`,         
    `pos_location`,
    `pos_type`,
    `promotion_type`,
    `create_time`,
    `operate_time`
from ods_promotion_pos_full 
where dt='2022-06-08';
8.6 营销渠道维度表
1）建表语句
DROP TABLE IF EXISTS dim_promotion_refer_full;
CREATE EXTERNAL TABLE dim_promotion_refer_full
(
    `id`                    STRING COMMENT '营销渠道ID',
    `refer_name`          STRING COMMENT '营销渠道名称',
    `create_time`         STRING COMMENT '创建时间',
    `operate_time`        STRING COMMENT '修改时间'
) COMMENT '营销渠道维度表'
    PARTITIONED BY (`dt` STRING)
    STORED AS ORC
    LOCATION '/warehouse/gmall/dim/dim_promotion_refer_full/'
    TBLPROPERTIES ('orc.compress' = 'snappy');
    insert overwrite table dim_promotion_refer_full partition(dt='2022-06-08')
select
    `id`, 
    `refer_name`,
    `create_time`,
    `operate_time`   
from ods_promotion_refer_full 
where dt='2022-06-08';
8.7 日期维度表
1）建表语句
DROP TABLE IF EXISTS dim_date;
CREATE EXTERNAL TABLE dim_date
(
    `date_id`    STRING COMMENT '日期ID',
    `week_id`    STRING COMMENT '周ID,一年中的第几周',
    `week_day`   STRING COMMENT '周几',
    `day`         STRING COMMENT '每月的第几天',
    `month`       STRING COMMENT '一年中的第几月',
    `quarter`    STRING COMMENT '一年中的第几季度',
    `year`        STRING COMMENT '年份',
    `is_workday` STRING COMMENT '是否是工作日',
    `holiday_id` STRING COMMENT '节假日'
) COMMENT '日期维度表'
    STORED AS ORC
    LOCATION '/warehouse/gmall/dim/dim_date/'
    TBLPROPERTIES ('orc.compress' = 'snappy');
    DROP TABLE IF EXISTS tmp_dim_date_info;
CREATE EXTERNAL TABLE tmp_dim_date_info (
    `date_id`       STRING COMMENT '日',
    `week_id`       STRING COMMENT '周ID',
    `week_day`      STRING COMMENT '周几',
    `day`            STRING COMMENT '每月的第几天',
    `month`          STRING COMMENT '第几月',
    `quarter`       STRING COMMENT '第几季度',
    `year`           STRING COMMENT '年',
    `is_workday`    STRING COMMENT '是否是工作日',
    `holiday_id`    STRING COMMENT '节假日'
) COMMENT '时间维度表'
ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t'
LOCATION '/warehouse/gmall/tmp/tmp_dim_date_info/';
insert overwrite table dim_date select * from tmp_dim_date_info;
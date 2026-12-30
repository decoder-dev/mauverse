from typing import Any

from apps.database.db_connect import debt_db_connect, schedule_db_connect
from apps.database.utils import execute_query


def get_user_info_query(username: str) -> dict[str, Any]:
    user_query = """
            SELECT roleid, groupname, username
            FROM lko.users
            WHERE username = %s
            LIMIT 2;
        """

    user_info = execute_query(debt_db_connect, user_query, (username,))

    if len(user_info) != 1:
        return {}

    result = {
        "roleid": user_info[0][0],
        "groupname": user_info[0][1],
        "username": user_info[0][2],
        "groupid": "",
        "speciality": "",
    }

    if not user_info[0][1]:
        return result
    group_info = get_group_id(result["groupname"])
    return {**result, **group_info}


def get_group_id(group_name: str) -> dict[str, Any]:
    result = {}
    group_query = """
                    SELECT UID, groups.group, speciality
                    FROM 1c.groups
                    WHERE groups.group = %s;
                """
    group_info = execute_query(schedule_db_connect, group_query, (group_name.upper(),))

    if len(group_info) == 1:
        result["groupid"] = group_info[0][0]
        result["speciality"] = group_info[0][2]
    else:
        result["error"] = "Группа не найдена"
    return result


def get_subgroups(group_name: str) -> dict[str, Any]:
    normalized = group_name.strip().upper()
    if not normalized:
        return {"error": "Не указана группа", "subgroups": []}

    # A hyphenated name prefix is not a group relationship. Use the actual
    # parent UID so similarly named groups cannot contribute their lessons.
    group_query = """
                SELECT g.UID, g.`group`, g.speciality, g.UID_mg
                FROM `1c`.`groups` AS g
                WHERE g.`group` = %s OR g.UID_mg IN (
                    SELECT parent.UID FROM `1c`.`groups` AS parent
                    WHERE parent.`group` = %s
                )
                ORDER BY g.maingroup_id ASC, g.`group` ASC, g.UID ASC;
            """

    group_info = execute_query(schedule_db_connect, group_query, (normalized, normalized))
    parents = [row for row in group_info if row[1].strip().upper() == normalized]
    if len(parents) != 1 or not parents[0][0]:
        return {"error": "Группа не найдена", "subgroups": []}

    parent = parents[0]
    parent_uid = str(parent[0]).casefold()
    subgroups = []
    seen = {parent_uid}
    for child in group_info:
        if not child[0] or not child[3] or str(child[3]).casefold() != parent_uid:
            continue
        child_uid = str(child[0]).casefold()
        if child_uid in seen:
            continue
        seen.add(child_uid)
        subgroups.append({"groupid": child[0], "name": child[1]})

    return {"groupid": parent[0], "speciality": parent[2], "subgroups": subgroups}
